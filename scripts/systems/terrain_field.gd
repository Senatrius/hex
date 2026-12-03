class_name TerrainField
extends RefCounted
## A smooth height field built from the hex heights, cut into thin horizontal
## slices, for a layered, cut-paper terrain whose shapes do not show the hex
## grid. Gameplay keeps using the regular grid.
##
## How the field is made:
## - Every point looks up its hex through a smooth noise warp, so hex borders
##   bend into irregular, lobed shapes. Every hex keeps its six neighbours.
## - Every hex's top is flat at its exact height. A higher hex spills a slope
##   (its skirt) onto the lower hexes beside it, at most `skirt_width` wide.
## - The slices are the field's contour lines, several per height level, so
##   they fan out across the skirt like terraces. Contour lines of one field
##   never cross, so every slice sits on top of the one below it.
##
## Within flat_radius of its centre, every hex is flat at its own height.
##
## Usage: TerrainField.new(grid, level_count, settings), build(), then outlines().

## Distances are in world units.
class Settings:
	var slices_per_level := 3
	## Distance between field samples. Smaller traces finer detail, but the
	## work grows with the square of 1 / sample_spacing.
	var sample_spacing := 0.2
	## Bends hex borders; its frequency is per world unit.
	var warp_noise: Noise
	## How far the warp may move a hex border.
	var warp_amount := 0.3
	## How far a higher hex's slope may spill onto a lower neighbour. Must stay
	## below hex_size, so only direct neighbours can reach a point.
	var skirt_width := 0.45
	## Share (0..1) of the skirt that a one-level step falls across. Taller
	## cliffs fall across more of it, never past skirt_width.
	var step_spread := 0.55
	## Every hex is flat at its own height within this distance of its centre,
	## for towers and units: skirts give way around it. pad_radius() caps it.
	var flat_radius := 0.4
	## 0: the skirt is the same all along a cliff. Higher: where the noise is
	## above 0, the skirt gets steeper and narrower, by up to 1 + 2 * this.
	var skirt_variation := 1.5
	## Outline points closer than this to a straight line through their
	## neighbours are dropped. 0 keeps every point.
	var simplify := 0.02

const SQRT3: float = 1.7320508075688772
const OUTSIDE: float = -1.0
## Rows of samples per worker task.
const BAND_ROWS: int = 32
## Keeps contour heights off whole levels, where flat tops lie exactly.
const ISO_OFFSET: float = 0.0137
## Most the field rises past a border with a lower hex, as a share of one
## slice. Below 1, so it never adds a slice.
const EDGE_LIFT: float = 0.45
## Width of the band around a flat pad where the skirt fades back in, as a
## fraction of hex_size.
const PAD_FADE: float = 0.15
## Noise rarely gets near -1 or 1, so the warp scales it up by this much (and
## caps its length) to reach warp_amount over a fair share of the map.
const WARP_GAIN: float = 1.75

## Marching squares. A cell's corners are samples (i, j) = 1, (i+1, j) = 2,
## (i+1, j+1) = 4 and (i, j+1) = 8; a case adds the bits of the corners at or
## above the contour height. Edges: 0 = bottom, 1 = right, 2 = top, 3 = left.
## Each case lists (from edge, to edge) pairs, one per outline piece, with the
## land on the left of the piece.
const CASES: Array = [
	[], [0, 3], [1, 0], [1, 3], [2, 1], [0, 3, 2, 1], [2, 0], [2, 3],
	[3, 2], [0, 2], [1, 0, 3, 2], [1, 2], [3, 1], [0, 1], [3, 0], [],
]
## Saddle cases when the cell's centre is land: the two land corners join up.
const SADDLE_5_JOINED: Array = [0, 1, 2, 3]
const SADDLE_10_JOINED: Array = [1, 2, 3, 0]

var grid: HexGrid
var level_count: int
var settings: Settings

## Field samples in levels (a hex at height 3 is 3.0), row by row along Z.
var values := PackedFloat32Array()
var columns := 0
var rows := 0
## World XZ position of sample (0, 0).
var origin := Vector2.ZERO

# Hexes, in a table indexed (r - _r_min) * _q_count + (q - _q_min), with an
# empty ring around the map so that skirts can spill over its edge.
var _q_min := 0
var _r_min := 0
var _q_count := 0
var _r_count := 0
var _hex_heights := PackedInt32Array()
## Bit d is set when the neighbour in HexGrid.DIRECTIONS[d] is higher (or
## lower, for _lower_neighbours).
var _higher_neighbours := PackedByteArray()
var _lower_neighbours := PackedByteArray()

# Per-sample noise, 0..255.
var _warp_x := PackedByteArray()
var _warp_z := PackedByteArray()
var _skirt_noise := PackedByteArray()

var _mutex := Mutex.new()
var _bands: Array[PackedFloat32Array] = []
# Cells each slice crosses, sorted by slice (see _sort_cells_by_slice()).
var _slice_cells := PackedInt32Array()
var _slice_starts := PackedInt32Array()
var _outlines: Array = []


func _init(p_grid: HexGrid, p_level_count: int, p_settings: Settings) -> void:
	grid = p_grid
	level_count = p_level_count
	settings = p_settings


func slice_count() -> int:
	return level_count * settings.slices_per_level


## The flat pad radius actually used: settings.flat_radius, capped so that the
## pad and the skirt's fade-out around it fit inside the hex even after the warp.
func pad_radius() -> float:
	return clampf(settings.flat_radius, 0.0, _pad_limit())


## Width of the band around a pad where the skirt fades back in.
func _pad_fade() -> float:
	return maxf(minf(PAD_FADE * grid.hex_size, _pad_limit() - pad_radius()), 0.001)


func _pad_limit() -> float:
	return maxf(grid.hex_size * SQRT3 * 0.5 - settings.warp_amount, 0.0)


## Fills `values`. Spreads the work over all CPU cores.
func build() -> void:
	_build_hex_table()
	var spacing := settings.sample_spacing
	var margin := grid.hex_size + settings.warp_amount + settings.skirt_width + 2.0 * spacing
	var bounds := _hex_centre_bounds().grow(margin)
	origin = bounds.position
	columns = ceili(bounds.size.x / spacing) + 1
	rows = ceili(bounds.size.y / spacing) + 1

	_warp_x = _noise_bytes(Vector2.ZERO)
	_warp_z = _noise_bytes(Vector2(1031.7, -517.3))
	_skirt_noise = _noise_bytes(Vector2(-2087.1, 1499.9))

	var band_count := ceili(float(rows) / BAND_ROWS)
	_bands.resize(band_count)
	var task := WorkerThreadPool.add_group_task(_fill_band, band_count, -1, false,
			"TerrainField samples")
	WorkerThreadPool.wait_for_group_task_completion(task)

	values = PackedFloat32Array()
	for band in _bands:
		values.append_array(band)
	_bands.clear()
	_warp_x = PackedByteArray()
	_warp_z = PackedByteArray()
	_skirt_noise = PackedByteArray()


## The outlines of every slice, land on the left, in the layout
## TerrainGenerator.extract_all_outlines() returns: index s (1..slice_count())
## holds the loops of slice s, whose top lies s / slices_per_level levels up.
## Index 0 is unused. Call build() first.
func outlines() -> Array:
	_sort_cells_by_slice()
	_outlines.resize(slice_count() + 1)
	_outlines[0] = []
	var task := WorkerThreadPool.add_group_task(_trace_slice, slice_count(), -1, false,
			"TerrainField outlines")
	WorkerThreadPool.wait_for_group_task_completion(task)
	_slice_cells = PackedInt32Array()
	_slice_starts = PackedInt32Array()
	var result := _outlines
	_outlines = []
	return result


func _build_hex_table() -> void:
	var low := Vector2i(1 << 30, 1 << 30)
	var high := -low
	for hex: Vector2i in grid.heights:
		low = low.min(hex)
		high = high.max(hex)
	_q_min = low.x - 1
	_r_min = low.y - 1
	_q_count = high.x - low.x + 3
	_r_count = high.y - low.y + 3

	_hex_heights.resize(_q_count * _r_count)
	_hex_heights.fill(int(OUTSIDE))
	for hex: Vector2i in grid.heights:
		_hex_heights[(hex.y - _r_min) * _q_count + hex.x - _q_min] = \
				clampi(grid.heights[hex], 0, level_count)

	_higher_neighbours.resize(_hex_heights.size())
	_lower_neighbours.resize(_hex_heights.size())
	for r in _r_count:
		for q in _q_count:
			var own := _hex_heights[r * _q_count + q]
			var higher_mask := 0
			var lower_mask := 0
			for direction in 6:
				var step := HexGrid.DIRECTIONS[direction]
				var nq := q + step.x
				var nr := r + step.y
				if nq < 0 or nq >= _q_count or nr < 0 or nr >= _r_count:
					continue
				var neighbour := _hex_heights[nr * _q_count + nq]
				if neighbour > own:
					higher_mask |= 1 << direction
				elif neighbour < own:
					lower_mask |= 1 << direction
			_higher_neighbours[r * _q_count + q] = higher_mask
			_lower_neighbours[r * _q_count + q] = lower_mask


func _hex_centre_bounds() -> Rect2:
	var bounds := Rect2()
	var first := true
	for hex: Vector2i in grid.heights:
		var centre := grid.axial_to_world(hex)
		var point := Vector2(centre.x, centre.z)
		if first:
			bounds = Rect2(point, Vector2.ZERO)
			first = false
		else:
			bounds = bounds.expand(point)
	return bounds


## The warp noise at every sample (moved by `shift` world units), 0..255 for
## -1..1. Noise.get_image() reads the noise at whole pixels, so a copy of the
## noise is scaled to make pixel (i, j) land on sample (i, j).
func _noise_bytes(shift: Vector2) -> PackedByteArray:
	var noise: Noise = settings.warp_noise.duplicate()
	var spacing := settings.sample_spacing
	if noise is FastNoiseLite:
		var fast := noise as FastNoiseLite
		fast.frequency *= spacing
		fast.offset = Vector3((origin.x + shift.x) / spacing, (origin.y + shift.y) / spacing, 0.0)
		fast.domain_warp_frequency *= spacing
		fast.domain_warp_amplitude /= spacing
	return noise.get_image(columns, rows, false, false, false).get_data()


## Worker task: computes rows [band * BAND_ROWS, ...) of the field.
func _fill_band(band: int) -> void:
	var first_row := band * BAND_ROWS
	var end_row := mini(first_row + BAND_ROWS, rows)

	var hex_size := grid.hex_size
	var spacing := settings.sample_spacing
	var warp_amount := settings.warp_amount
	var warp_scale := warp_amount / 127.5 * WARP_GAIN
	var width := maxf(settings.skirt_width, 0.001)
	# A drop of `steepness` levels needs half the skirt; see the cone below.
	var steepness := 1.0 / clampf(settings.step_spread, 0.01, 0.99) - 1.0
	var variation := settings.skirt_variation / 63.75
	var pad_start := pad_radius()
	var pad_end := pad_start + _pad_fade()
	# The field keeps rising past a border with a lower hex at the skirt's
	# starting slope, for a sample and a half, by at most this many levels.
	var edge_slope := steepness / width
	var edge_band := 1.5 * spacing
	var edge_lift := EDGE_LIFT / settings.slices_per_level
	var inradius := hex_size * SQRT3 * 0.5
	var half_edge := hex_size * 0.5
	var r_step := 1.5 * hex_size
	var q_step := SQRT3 * hex_size
	var grid_x := grid.origin.x
	var grid_z := grid.origin.z

	var heights := _hex_heights
	var higher := _higher_neighbours
	var lower := _lower_neighbours
	var warp_x := _warp_x
	var warp_z := _warp_z
	var skirt_noise := _skirt_noise
	var q_min := _q_min
	var r_min := _r_min
	var q_count := _q_count
	var r_count := _r_count

	var result := PackedFloat32Array()
	result.resize((end_row - first_row) * columns)
	var out := 0
	for j in range(first_row, end_row):
		var z := origin.y + j * spacing
		var sample := j * columns
		for i in columns:
			var shift_x := (warp_x[sample] - 127.5) * warp_scale
			var shift_z := (warp_z[sample] - 127.5) * warp_scale
			var shift_squared := shift_x * shift_x + shift_z * shift_z
			if shift_squared > warp_amount * warp_amount:
				var shorten := warp_amount / sqrt(shift_squared)
				shift_x *= shorten
				shift_z *= shorten
			var wx := origin.x + i * spacing + grid_x + shift_x
			var wz := z + grid_z + shift_z
			# The hex under the warped point: axial coordinates, cube-rounded.
			var fr := wx / r_step
			var fq := wz / q_step - fr * 0.5
			var fs := -fq - fr
			var rq := roundf(fq)
			var rr := roundf(fr)
			var rs := roundf(fs)
			var dq := absf(rq - fq)
			var dr := absf(rr - fr)
			if dq > dr and dq > absf(rs - fs):
				rq = -rr - rs
			elif dr > absf(rs - fs):
				rr = -rq - rs
			var q := int(rq) - q_min
			var r := int(rr) - r_min

			var value := OUTSIDE
			if q >= 0 and q < q_count and r >= 0 and r < r_count:
				var hex := r * q_count + q
				var own := float(heights[hex])
				value = own
				var higher_mask := higher[hex]
				var any_mask := higher_mask | lower[hex]
				if any_mask != 0:
					# Some stretches get a narrower skirt: distances count longer.
					var stretch := 1.0 + maxf(0.0, skirt_noise[sample] - 127.5) * variation
					var nearest_lower := edge_band
					for direction in 6:
						var bit := 1 << direction
						if any_mask & bit == 0:
							continue
						var step := HexGrid.DIRECTIONS[direction]
						var nq := q + step.x
						var nr := r + step.y
						# Distance from the warped point to that neighbour hex, which
						# has its corners on the X axis (Inigo Quilez's sdHexagon).
						var px := absf(wx - (nr + r_min) * r_step)
						var pz := absf(wz - (nq + q_min + (nr + r_min) * 0.5) * q_step)
						var fold := 0.5 * pz - 0.866025404 * px
						if fold < 0.0:
							px += SQRT3 * fold
							pz -= fold
						var ex := px - clampf(px, -half_edge, half_edge)
						var ez := pz - inradius
						var distance := sqrt(ex * ex + ez * ez) if ez > 0.0 else 0.0
						if higher_mask & bit == 0:
							nearest_lower = minf(nearest_lower, distance)
							continue
						distance *= stretch
						if distance < width:
							# A cone that starts at the neighbour's height on its border
							# and drops ever faster, reaching -inf at skirt_width.
							var cone := heights[nr * q_count + nq] \
									- steepness * distance / (width - distance)
							value = maxf(value, cone)
					if nearest_lower < edge_band:
						# Near a lower neighbour, keep rising a little past the border
						# instead of turning flat, so the field has no sharp corner there
						# for the contours to snap to. It stays below the next slice up.
						value = maxf(value, own + minf(edge_lift, edge_slope * nearest_lower))
					if value > own:
						# Keep the pad around the hex centre flat: the skirt gives way
						# smoothly. Pads end inside every hex border, so this never
						# breaks the field where two hexes meet.
						var to_centre_x := wx - shift_x - (r + r_min) * r_step
						var to_centre_z := wz - shift_z - (q + q_min + (r + r_min) * 0.5) * q_step
						var from_centre := sqrt(to_centre_x * to_centre_x + to_centre_z * to_centre_z)
						value = own + (value - own) * smoothstep(pad_start, pad_end, from_centre)
			result[out] = value
			out += 1
			sample += 1

	_mutex.lock()
	_bands[band] = result
	_mutex.unlock()


## Lists, for every slice, the cells its contour passes through, in one array
## sorted by slice: slice s owns _slice_cells[_slice_starts[s] .. _slice_starts[s + 1]).
func _sort_cells_by_slice() -> void:
	var per_level := float(settings.slices_per_level)
	var last_slice := slice_count()
	var samples := values
	var cells := PackedInt32Array()
	var slices := PackedInt32Array()
	var counts := PackedInt32Array()
	counts.resize(last_slice + 2)

	for j in rows - 1:
		var k := j * columns
		for i in columns - 1:
			var a := samples[k]
			var b := samples[k + 1]
			var c := samples[k + columns + 1]
			var d := samples[k + columns]
			var low := minf(minf(a, b), minf(c, d))
			var high := maxf(maxf(a, b), maxf(c, d))
			if high > low:
				# Slice s is land where the field is at least s / per_level - ISO_OFFSET.
				var first := maxi(floori((low + ISO_OFFSET) * per_level) + 1, 1)
				var last := mini(floori((high + ISO_OFFSET) * per_level), last_slice)
				for s in range(first, last + 1):
					cells.append(k)
					slices.append(s)
					counts[s] += 1
			k += 1

	_slice_starts.resize(last_slice + 2)
	var total := 0
	for s in last_slice + 2:
		_slice_starts[s] = total
		total += counts[s]
	var next_free := _slice_starts.duplicate()
	_slice_cells.resize(cells.size())
	for n in cells.size():
		var s := slices[n]
		_slice_cells[next_free[s]] = cells[n]
		next_free[s] += 1


## Worker task: traces and simplifies the outlines of slice `index + 1`.
func _trace_slice(index: int) -> void:
	var slice := index + 1
	var iso := float(slice) / settings.slices_per_level - ISO_OFFSET
	var samples := values
	var cells := _slice_cells
	# Edge ids: sample index * 2 for the edge to the next sample along X,
	# + 1 for the edge to the next sample along Z.
	var next_edge := {}
	for n in range(_slice_starts[slice], _slice_starts[slice + 1]):
		var k := cells[n]
		var a := samples[k]
		var b := samples[k + 1]
		var c := samples[k + columns + 1]
		var d := samples[k + columns]
		var case_index := (1 if a >= iso else 0) | (2 if b >= iso else 0) \
				| (4 if c >= iso else 0) | (8 if d >= iso else 0)
		var pieces: Array = CASES[case_index]
		if case_index == 5 or case_index == 10:
			if (a + b + c + d) * 0.25 >= iso:
				pieces = SADDLE_5_JOINED if case_index == 5 else SADDLE_10_JOINED
		for p in range(0, pieces.size(), 2):
			next_edge[_edge_id(k, pieces[p])] = _edge_id(k, pieces[p + 1])

	var min_area := 4.0 * settings.sample_spacing * settings.sample_spacing
	var loops: Array[PackedVector2Array] = []
	for first: int in next_edge.keys():
		if not next_edge.has(first):
			continue  # Already part of an earlier loop.
		var loop := PackedVector2Array()
		var edge := first
		while next_edge.has(edge):
			loop.append(_edge_point(edge, iso))
			var following: int = next_edge[edge]
			next_edge.erase(edge)
			edge = following
		# Specks: a few samples of noise, not worth a slab.
		if absf(_signed_area(loop)) < min_area:
			continue
		loops.append(TerrainGenerator.simplify_loop(loop, settings.simplify))

	_mutex.lock()
	_outlines[slice] = loops
	_mutex.unlock()


func _edge_id(cell: int, edge: int) -> int:
	match edge:
		0: return cell * 2
		1: return (cell + 1) * 2 + 1
		2: return (cell + columns) * 2
		_: return cell * 2 + 1


## Where the contour at `iso` crosses an edge, by linear interpolation.
func _edge_point(edge: int, iso: float) -> Vector2:
	var sample := edge >> 1
	var along_z := edge & 1 == 1
	var a := values[sample]
	var b := values[sample + (columns if along_z else 1)]
	var t := (iso - a) / (b - a)
	var i := sample % columns
	@warning_ignore("integer_division")
	var j := sample / columns
	var spacing := settings.sample_spacing
	if along_z:
		return origin + Vector2(i, j + t) * spacing
	return origin + Vector2(i + t, j) * spacing


static func _signed_area(points: PackedVector2Array) -> float:
	var area := 0.0
	var count := points.size()
	for i in count:
		area += points[i].cross(points[(i + 1) % count])
	return area * 0.5
