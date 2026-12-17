class_name HexShape
extends RefCounted
## The smooth terrain style, after Dorfromantik: the painted hexes still say
## what is where, but the terrain's outlines are rounded instead of following
## hex edges. Levels that are a slope apart blend over a rounded slope; levels
## at least cliff_levels apart keep a steep face along the hex edges; the
## shore is a soft beach down to the sea floor, and a river one hex wide is
## drawn narrower than its hexes (HexShapeSettings.river_width).
##
## The terrain is one height field: for each level, how far a point is inside
## the region at that level or above (see Area), turned into a 0-1 rise over
## the slope's width; a point's level is the sum of those rises. Everything
## that asks HexGrid.surface_y() gets exactly the height the mesh has, and both
## hexes on an edge work out the same heights there, so there are no cracks.
##
## The mesh is a triangle lattice: each hex is six triangles (centre and two
## corners), each cut into detail^2 smaller ones; hexes with nothing changing
## in them keep the edge points but fewer inside. The lattice of neighbouring
## hexes meets exactly along their edges, and cliffs run along lattice lines.
## Usage: build_chunk(grid, hexes, style) with grid.shape set.

## Steepest a triangle may be (its normal's up part) and still be ground;
## steeper ones are drawn as cliff.
const CLIFF_STEEPNESS := 0.6
## How far an edge between two levels counts towards whether the slope near a
## point is a cliff, as a part of hex_size. Keep it under about 0.85, so a
## point on an edge sees the same edges from both hexes.
const EDGE_REACH := 0.6
## Shore distance (in hex sizes) of water with no shore in reach (as HexWater).
const NO_SHORE := 2.0


static func build_chunk(grid: HexGrid, hexes: Array, style: HexTerrain.Style) -> HexTerrain.MeshData:
	var data := HexTerrain.MeshData.new()
	for hex: Vector2i in hexes:
		_add_hex(data, grid, style, hex)
	return data


## Whether a hex and its neighbours are all on one level, so the hex is flat
## all over (all water counts too: it's all wide water).
static func is_level_around(grid: HexGrid, hex: Vector2i) -> bool:
	var level := _level_of(grid, hex)
	for direction in HexGrid.DIRECTIONS:
		if _level_of(grid, hex + direction) != level:
			return false
	return true


## Height of the ground (without the bumps) at a map-space X/Z point. Pass
## the point's hex's Area when asking about many points in one hex.
static func ground_y(grid: HexGrid, point: Vector2, area: Area = null) -> float:
	if area != null:
		return height_of(grid.shape, area.level_at(point))
	# Most points are on flat ground: if everything within two hexes of the
	# nearest hex centre is one level, so is the point, wherever the corner
	# wobble put the cell's border (looking that up costs more).
	var guess := grid.world_to_axial(Vector3(point.x, 0.0, point.y))
	var level := _level_of(grid, guess)
	var same := true
	for dq in range(-2, 3):
		for dr in range(maxi(-2, -dq - 2), mini(2, -dq + 2) + 1):
			if _level_of(grid, guess + Vector2i(dq, dr)) != level:
				same = false
				break
		if not same:
			break
	if same:
		return height_of(grid.shape, level)
	var hex := grid.hex_at(Vector3(point.x, 0.0, point.y))
	if is_level_around(grid, hex):
		return height_of(grid.shape, _level_of(grid, hex))
	return height_of(grid.shape, Area.new(grid, hex).level_at(point))


## Distance from a point on the water to where the shore meets the water
## surface, in world units, up to NO_SHORE hex sizes; for the water shader's
## foam and shallows. For many points in one hex, make a Shore once instead.
static func shore_distance(grid: HexGrid, point: Vector2) -> float:
	return Shore.new(grid, grid.hex_at(Vector3(point.x, 0.0, point.y))).distance(point)


## The shore around one hex: the rounded land and one-hex river channels
## within two hexes. Every point is measured the same way, so the distance has
## no steps between hexes.
class Shore:
	var land: Array[PackedVector2Array] = []
	## River hexes: their outline, and their channels' ends.
	var rivers: Array[PackedVector2Array] = []
	var channels: Array[PackedVector2Array] = []
	var rounding := 0.0
	var half_river := 0.0
	var offset := 0.0
	var cap := 0.0

	func _init(grid: HexGrid, hex: Vector2i) -> void:
		var settings := grid.shape
		cap = NO_SHORE * grid.hex_size
		rounding = settings.rounding
		half_river = settings.river_width * 0.5
		# The waterline sits a little way up the beach from the hexes' border.
		var floor_y := -settings.base_depth
		var share := clampf((grid.water_y - floor_y) / maxf(settings.level_height - floor_y, 1e-5),
				0.0, 1.0)
		offset = (share - 0.5) * settings.shore_width
		var keep := clampf(1.0 - rounding / (grid.hex_size * 0.866), 0.05, 1.0)
		var here_3d := grid.axial_to_world(hex)
		var here := Vector2(here_3d.x, here_3d.z)
		for dq in range(-2, 3):
			for dr in range(maxi(-2, -dq - 2), mini(2, -dq + 2) + 1):
				var h := hex + Vector2i(dq, dr)
				var centre_3d := grid.axial_to_world(h)
				var centre := Vector2(centre_3d.x, centre_3d.z)
				if centre.distance_to(here) > cap + 2.0 * grid.hex_size:
					continue
				var level := HexShape._level_of(grid, h)
				if level >= 1:
					var polygon := grid.corners_2d(h)
					for k in 6:
						polygon[k] = centre + (polygon[k] - centre) * keep
					land.append(polygon)
				elif HexGrid.distance(h, hex) <= 1 and not HexShape._is_open(grid, h) \
						and not HexShape._has_cliff_bank(grid, h):
					var ends := PackedVector2Array()
					for direction in HexGrid.DIRECTIONS:
						var other: Vector2i = h + direction
						if HexShape._level_of(grid, other) == 0:
							var far := grid.axial_to_world(other)
							ends.append(centre)
							ends.append(Vector2(far.x, far.z))
					rivers.append(grid.corners_2d(h))
					channels.append(ends)

	func distance(point: Vector2) -> float:
		var nearest := cap
		for polygon in land:
			nearest = minf(nearest, HexShape._polygon_distance(polygon, point) - rounding)
		for r in rivers.size():
			# A one-hex river: its banks are its own hex outside the channel.
			# Points on the hex's border (the water sheet has many) count.
			if HexShape._polygon_distance(rivers[r], point) > 0.01:
				continue
			var ends := channels[r]
			var channel := INF
			for e in range(0, ends.size(), 2):
				var on := Geometry2D.get_closest_point_to_segment(point, ends[e], ends[e + 1])
				channel = minf(channel, point.distance_to(on))
			nearest = minf(nearest, half_river - channel)
		return clampf(nearest + offset, 0.0, cap)


## Signed distance from a point to a convex polygon: negative inside.
static func _polygon_distance(polygon: PackedVector2Array, p: Vector2) -> float:
	var nearest := INF
	var count := polygon.size()
	for k in count:
		var on := Geometry2D.get_closest_point_to_segment(p, polygon[k], polygon[(k + 1) % count])
		nearest = minf(nearest, p.distance_squared_to(on))
	nearest = sqrt(nearest)
	return -nearest if Geometry2D.is_point_in_polygon(p, polygon) else nearest


## World height of a level (fractions on slopes). Level 0 is the sea floor.
static func height_of(settings: HexShapeSettings, level: float) -> float:
	var shaped := _terrace_height(settings, level)
	if shaped < 1.0:
		return lerpf(-settings.base_depth, settings.level_height, shaped)
	return shaped * settings.level_height


## Terraces, as HexTerraces draws them: within every level, ramps and flat
## steps take turns, starting and ending with a ramp.
static func _terrace_height(settings: HexShapeSettings, level: float) -> float:
	if settings.terraces <= 0:
		return level
	var whole := floorf(level)
	var steps := 2 * settings.terraces + 1
	var position := (level - whole) * steps
	var part := mini(floori(position), steps - 1)
	var rise := 1.0 / (settings.terraces + 1)
	@warning_ignore("integer_division")
	var ramps_before := (part + 1) / 2
	if part % 2 == 0:
		return whole + (ramps_before + (position - part)) * rise
	return whole + ramps_before * rise


static func _level_of(grid: HexGrid, hex: Vector2i) -> int:
	# Off the map is sea, so the land at the map's edge runs down into it.
	return maxi(grid.get_height(hex), 0)


static func _add_hex(data: HexTerrain.MeshData, grid: HexGrid, style: HexTerrain.Style,
		hex: Vector2i) -> void:
	var settings := grid.shape
	var area := Area.new(grid, hex)
	var n := maxi(settings.detail, 1)
	var centre_3d := grid.axial_to_world(hex)
	var centre := Vector2(centre_3d.x, centre_3d.z)
	var corners := grid.corners_2d(hex)
	if area.flat or area.low == area.high and area.channel_b.is_empty():
		_add_flat_hex(data, grid, style, centre, corners, float(area.low), n)
		return
	# The spokes (centre to each corner) are shared by two triangles: worked
	# out once.
	var spoke_points: Array[PackedVector3Array] = []
	var spoke_levels: Array[PackedFloat32Array] = []
	for k in 6:
		var line := PackedVector3Array()
		var line_levels := PackedFloat32Array()
		for i in n + 1:
			var p := _lattice(centre, corners[k], corners[(k + 1) % 6], i, 0, n)
			var level := area.level_at(p)
			line_levels.append(level)
			line.append(Vector3(p.x, height_of(settings, level) + grid.surface_offset(p), p.y))
		spoke_points.append(line)
		spoke_levels.append(line_levels)
	for k in 6:
		var a := corners[k]
		var b := corners[(k + 1) % 6]
		var next := (k + 1) % 6
		# Lattice points (i towards a, j towards b), row by row.
		var points := PackedVector3Array()
		var levels := PackedFloat32Array()
		for i in n + 1:
			for j in n - i + 1:
				if j == 0:
					points.append(spoke_points[k][i])
					levels.append(spoke_levels[k][i])
					continue
				if i == 0:
					points.append(spoke_points[next][j])
					levels.append(spoke_levels[next][j])
					continue
				var p := _lattice(centre, a, b, i, j, n)
				var level := area.level_at(p)
				levels.append(level)
				points.append(Vector3(p.x, height_of(settings, level) + grid.surface_offset(p), p.y))
		var row_start := PackedInt32Array()
		var start := 0
		for i in n + 1:
			row_start.append(start)
			start += n - i + 1
		for i in n:
			for j in n - i:
				var p00 := row_start[i] + j
				var p10 := row_start[i + 1] + j
				var p01 := p00 + 1
				_triangle(data, style, points, levels, p00, p10, p01)
				if j < n - i - 1:
					_triangle(data, style, points, levels, p10, p10 + 1, p01)


## A hex with nothing changing in it: its edges have the full lattice's
## points (so neighbours meet it exactly), the inside fewer, enough for the
## bumps.
static func _add_flat_hex(data: HexTerrain.MeshData, grid: HexGrid, style: HexTerrain.Style,
		centre: Vector2, corners: PackedVector2Array, level: float, n: int) -> void:
	var y := height_of(grid.shape, level)
	var color := _color_at(style, level)
	var inner_steps := maxi(n / 2, 1)
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for k in 6:
		var a := corners[k]
		var b := corners[(k + 1) % 6]
		for j in n:
			var p := _lattice(centre, a, b, n - j, j, n)
			outer.append(Vector3(p.x, y + grid.surface_offset(p), p.y))
		for j in inner_steps:
			var on_edge := a.lerp(b, float(j) / inner_steps)
			var p := centre.lerp(on_edge, 0.5)
			inner.append(Vector3(p.x, y + grid.surface_offset(p), p.y))
	var middle := Vector3(centre.x, y + grid.surface_offset(centre), centre.y)
	for i in inner.size():
		_flat_triangle(data, middle, inner[i], inner[(i + 1) % inner.size()], color)
	# The strip between the rings: step along whichever ring is behind.
	var i := 0
	var o := 0
	var inner_count := inner.size()
	var outer_count := outer.size()
	while i < inner_count or o < outer_count:
		var inner_next := float(i + 1) / inner_count
		var outer_next := float(o + 1) / outer_count
		if o < outer_count and (i >= inner_count or outer_next <= inner_next):
			_flat_triangle(data, inner[i % inner_count], outer[o], outer[(o + 1) % outer_count], color)
			o += 1
		else:
			_flat_triangle(data, inner[i], inner[(i + 1) % inner_count], outer[o % outer_count], color)
			i += 1


static func _flat_triangle(data: HexTerrain.MeshData, a: Vector3, b: Vector3, c: Vector3,
		color: Color) -> void:
	if Vector2(b.x - a.x, b.z - a.z).cross(Vector2(c.x - a.x, c.z - a.z)) < 0.0:
		var swap := b
		b = c
		c = swap
	data.add_triangle(a, b, c, color, color, color, HexTerrain.KIND_GROUND, Vector3.ZERO)


## Lattice point (i, j) of the triangle centre, a, b. Points on the hex's edge
## are worked out the same way from both hexes, so they match bit for bit.
static func _lattice(centre: Vector2, a: Vector2, b: Vector2, i: int, j: int, n: int) -> Vector2:
	if i + j == n:
		if i == n:
			return a
		if j == n:
			return b
		# From the same end whichever hex asks.
		if a.x < b.x or (a.x == b.x and a.y < b.y):
			return a.lerp(b, float(j) / n)
		return b.lerp(a, float(i) / n)
	if j == 0:
		return centre.lerp(a, float(i) / n)
	if i == 0:
		return centre.lerp(b, float(j) / n)
	return centre + (a - centre) * (float(i) / n) + (b - centre) * (float(j) / n)


static func _triangle(data: HexTerrain.MeshData, style: HexTerrain.Style,
		points: PackedVector3Array, levels: PackedFloat32Array, ia: int, ib: int, ic: int) -> void:
	var a := points[ia]
	var b := points[ib]
	var c := points[ic]
	# Wound like HexTerraces: by the points seen from above.
	if Vector2(b.x - a.x, b.z - a.z).cross(Vector2(c.x - a.x, c.z - a.z)) < 0.0:
		var swap := ib
		ib = ic
		ic = swap
		b = points[ib]
		c = points[ic]
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	if absf(normal.normalized().y) < CLIFF_STEEPNESS:
		var low := minf(minf(a.y, b.y), c.y)
		var span := maxf(maxf(maxf(a.y, b.y), c.y) - low, 1e-5)
		var rock := style.cliff_color
		data.add_triangle(a, b, c, rock, rock, rock, HexTerrain.KIND_CLIFF,
				Vector3((a.y - low) / span, (b.y - low) / span, (c.y - low) / span))
		return
	data.add_triangle(a, b, c, _color_at(style, levels[ia]), _color_at(style, levels[ib]),
			_color_at(style, levels[ic]), HexTerrain.KIND_GROUND, Vector3.ZERO)


static func _color_at(style: HexTerrain.Style, level: float) -> Color:
	var below := floori(level)
	var above := ceili(level)
	var low_color := style.color_of(below)
	if above == below:
		return low_color
	return low_color.lerp(style.color_of(above), level - below)


## A hex and what lies within reach of it: everything that decides the
## terrain's height inside the hex. Keeps scratch space, so use one per thread.
##
## For each level, how far a point is inside the region at that level or above
## comes from the edges between hexes on either side of it (so the edges
## between two hexes of the same region don't count), signed by which hex the
## point is in, and capped at `reach`. Rounded outlines average that over a
## small ring of points around the point (a blur), which rounds outer corners
## and fills inner ones alike. Water is rounded hexes for wide water and
## channels for one-hex rivers. Cliffs use the unrounded value.
class Area:
	var grid: HexGrid
	var settings: HexShapeSettings
	## The hex, its neighbours (DIRECTIONS order), then the ring beyond.
	var hexes: Array[Vector2i] = []
	var levels := PackedInt32Array()
	## Water that fills its hex (not a one-hex river).
	var open: Array[bool] = []
	var centres := PackedVector2Array()
	var polygons: Array[PackedVector2Array] = []
	## Edges of the hex and its neighbours with different things on either
	## side: their ends and the two hexes' levels and whether they're open
	## water.
	var edge_a := PackedVector2Array()
	var edge_b := PackedVector2Array()
	var edge_i := PackedInt32Array()
	var edge_j := PackedInt32Array()
	## Edge vectors (b - a) and 1 / their squared length, for distances.
	var _edge_d := PackedVector2Array()
	var _edge_inv := PackedFloat32Array()
	## For each level above the lowest, the edges between its region and the
	## rest, and which of those are cliffs; then the open water's outline.
	var _straddling: Array[PackedInt32Array] = []
	var _cliff_edge: Array[PackedByteArray] = []
	var _open_edges := PackedInt32Array()
	## One-hex river channels, centre to centre.
	var channel_a := PackedVector2Array()
	var channel_b := PackedVector2Array()
	var low := 0
	var high := 0
	## Nothing changes anywhere in the hex.
	var flat := true

	var _index := {}
	var _reach := 1.0
	var _kernel := PackedVector2Array()
	var _distances := PackedFloat32Array()
	var _sharp := PackedFloat32Array()
	var _soft := PackedFloat32Array()
	var _half := PackedFloat32Array()
	var _cliff := PackedFloat32Array()

	func _init(p_grid: HexGrid, hex: Vector2i) -> void:
		grid = p_grid
		settings = grid.shape
		hexes.append(hex)
		for direction in HexGrid.DIRECTIONS:
			hexes.append(hex + direction)
		# The ring two steps out.
		for dq in range(-2, 3):
			for dr in range(maxi(-2, -dq - 2), mini(2, -dq + 2) + 1):
				if HexGrid.distance(Vector2i.ZERO, Vector2i(dq, dr)) == 2:
					hexes.append(hex + Vector2i(dq, dr))
		low = 1 << 20
		high = -1
		for n in hexes.size():
			var h := hexes[n]
			_index[h] = n
			var level := HexShape._level_of(grid, h)
			levels.append(level)
			open.append(level == 0 and HexShape._is_open(grid, h))
			if n < 7:
				low = mini(low, level)
				high = maxi(high, level)
		# Edges worth knowing, and channels: from the hex and its neighbours.
		var pairs: Array[Vector2i] = []
		for i in 7:
			for k in 6:
				var j: int = _index[hexes[i] + HexGrid.DIRECTIONS[k]]
				if levels[i] != levels[j] or open[i] != open[j]:
					if j < 7 and j < i:
						continue  # Added from the other side.
					pairs.append(Vector2i(i, k))
				if levels[i] == 0 and levels[j] == 0 and not (open[i] and open[j]) \
						and not (j < 7 and j < i):
					channel_a.append(Vector2(i, j))  # Filled in below.
		high = maxi(high, low)
		flat = pairs.is_empty() and channel_a.is_empty()
		if flat:
			return
		for n in hexes.size():
			var centre := grid.axial_to_world(hexes[n])
			centres.append(Vector2(centre.x, centre.z))
			polygons.append(grid.corners_2d(hexes[n]))
		_reach = settings.reach
		# Edges too far from the hex for any point in it to feel them.
		var feel := _reach + settings.rounding + grid.hex_size
		for pair in pairs:
			var i := pair.x
			var k := pair.y
			var a := polygons[i][k]
			var b := polygons[i][(k + 1) % 6]
			var on := Geometry2D.get_closest_point_to_segment(centres[0], a, b)
			if centres[0].distance_to(on) > feel:
				continue
			edge_i.append(i)
			edge_j.append(_index[hexes[i] + HexGrid.DIRECTIONS[k]])
			edge_a.append(a)
			edge_b.append(b)
			_edge_d.append(b - a)
			_edge_inv.append(1.0 / maxf((b - a).length_squared(), 1e-9))
		var ends := channel_a
		channel_a = PackedVector2Array()
		for end in ends:
			channel_a.append(centres[int(end.x)])
			channel_b.append(centres[int(end.y)])
		var radius := settings.rounding
		_kernel.append(Vector2.ZERO)
		if radius > 0.0:
			for k in 6:
				_kernel.append(Vector2.from_angle(PI / 6.0 + k * PI / 3.0) * radius)
		_distances.resize(edge_i.size())
		var count := high - low
		for n in maxi(count, 0):
			var l := low + 1 + n
			var straddling := PackedInt32Array()
			var cliffs := PackedByteArray()
			for e in edge_i.size():
				var a := levels[edge_i[e]]
				var b := levels[edge_j[e]]
				if (a >= l) != (b >= l):
					straddling.append(e)
					cliffs.append(1 if absi(a - b) >= grid.cliff_levels else 0)
			_straddling.append(straddling)
			_cliff_edge.append(cliffs)
		for e in edge_i.size():
			if open[edge_i[e]] != open[edge_j[e]]:
				_open_edges.append(e)
		_sharp.resize(count)
		_soft.resize(count)
		_half.resize(count)

	## The level at a point inside the hex (or on its border): fractions on
	## slopes.
	func level_at(p: Vector2) -> float:
		if flat:
			return float(low)
		var count := high - low
		if count <= 0:
			return float(low)
		var wobble := 0.0
		if settings.wobble > 0.0 and settings.wobble_noise != null:
			wobble = settings.wobble_noise.get_noise_2d(p.x * 3.0, p.y * 3.0) * settings.wobble
		_measure(p)
		var at := _containing(p)
		# First the point itself: unrounded values, how cliff-like each
		# outline is and its slope's half width. Where every outline is far
		# enough away that rounding can't reach the slope, that's the answer.
		var blur := false
		_cliff.resize(count)
		for n in count:
			var l := low + 1 + n
			_sharp[n] = _inside(l, at)
			_cliff[n] = _cliffness(l)
			var slope := settings.shore_width if l == 1 else settings.slope_width
			_half[n] = lerpf(slope, settings.cliff_width, _cliff[n]) * 0.5
			var rounded_here := -_water(p, at) if l == 1 else _sharp[n]
			_soft[n] = rounded_here
			if _cliff[n] < 1.0 and (l == 1 or settings.smooth_land) \
					and absf(rounded_here) < _half[n] + settings.rounding + absf(wobble) + 1e-3:
				blur = true
		if blur:
			for m in range(1, _kernel.size()):
				var q := p + _kernel[m]
				_measure(q)
				var q_at := _containing(q)
				for n in count:
					var l := low + 1 + n
					if l == 1:
						_soft[n] += -_water(q, q_at)
					elif settings.smooth_land:
						_soft[n] += _inside(l, q_at)
					else:
						_soft[n] += _sharp[n]
			for n in count:
				_soft[n] /= _kernel.size()
			if low == 0 and not channel_a.is_empty():
				# Blurring a narrow channel makes it shallow: along its middle
				# it keeps its full depth.
				_soft[0] = minf(_soft[0], -_channel(p))
		var level := float(low)
		for n in count:
			var inside := lerpf(_soft[n] + wobble, _sharp[n], _cliff[n])
			level += smoothstep(-_half[n], _half[n], inside)
		return level

	## Distances from q to every edge, into _distances.
	func _measure(q: Vector2) -> void:
		for e in _distances.size():
			var to := q - edge_a[e]
			var d := _edge_d[e]
			var t := clampf(to.dot(d) * _edge_inv[e], 0.0, 1.0)
			_distances[e] = (to - d * t).length()

	## Index of the hex q is in (the hexes of the area cover more than q can
	## reach).
	func _containing(q: Vector2) -> int:
		var guess: Vector2i = grid.world_to_axial(Vector3(q.x, 0.0, q.y))
		var start: int = _index.get(guess, 0)
		if Geometry2D.is_point_in_polygon(q, polygons[start]):
			return start
		for direction in HexGrid.DIRECTIONS:
			var n: int = _index.get(guess + direction, -1)
			if n >= 0 and Geometry2D.is_point_in_polygon(q, polygons[n]):
				return n
		return start

	## How far inside the region of level `l` and above (negative: outside)
	## the point last measured is, which is in hex `at`; capped at reach.
	func _inside(l: int, at: int) -> float:
		var nearest := _reach
		for e in _straddling[l - low - 1]:
			nearest = minf(nearest, _distances[e])
		return nearest if levels[at] >= l else -nearest

	## How far inside the water the point last measured (q, in hex `at`) is:
	## wide water fills its hexes, one-hex rivers are channels of river_width.
	func _water(q: Vector2, at: int) -> float:
		var nearest := _reach
		for e in _open_edges:
			nearest = minf(nearest, _distances[e])
		var inside := nearest if open[at] else -nearest
		inside = maxf(inside, _channel(q))
		return clampf(inside, -_reach, _reach)

	## How far inside the nearest river channel q is (very negative: none).
	func _channel(q: Vector2) -> float:
		var inside := -_reach
		var half := settings.river_width * 0.5
		for c in channel_a.size():
			var on := Geometry2D.get_closest_point_to_segment(q, channel_a[c], channel_b[c])
			inside = maxf(inside, half - q.distance_to(on))
		return inside

	## How much the edge of level l's region near the point last measured is
	## a cliff (0 to 1): nearer edges count more.
	func _cliffness(l: int) -> float:
		var weights := 0.0
		var cliff := 0.0
		var reach := EDGE_REACH * grid.hex_size
		var straddling := _straddling[l - low - 1]
		var cliffs := _cliff_edge[l - low - 1]
		for s in straddling.size():
			var near := 1.0 - _distances[straddling[s]] / reach
			if near <= 0.0:
				continue
			near *= near
			weights += near
			if cliffs[s] == 1:
				cliff += near
		return cliff / weights if weights > 0.0 else 0.0


## Whether a water hex has a cliff for a bank: such rivers fill their hex, as
## the terrain draws them (a canyon).
static func _has_cliff_bank(grid: HexGrid, hex: Vector2i) -> bool:
	for direction in HexGrid.DIRECTIONS:
		if _level_of(grid, hex + direction) >= grid.cliff_levels:
			return true
	return false


## Whether a water hex is part of wide water, which fills it: two water
## neighbours side by side (or none: a pond). Off the map counts as water.
static func _is_open(grid: HexGrid, hex: Vector2i) -> bool:
	var wet: Array[bool] = []
	var any := false
	for direction in HexGrid.DIRECTIONS:
		var neighbour: Vector2i = hex + direction
		var water := not grid.has_hex(neighbour) or grid.get_height(neighbour) <= 0
		wet.append(water)
		any = any or water
	if not any:
		return true
	for d in 6:
		if wet[d] and wet[(d + 1) % 6]:
			return true
	return false
