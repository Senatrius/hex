class_name RoadMesh
extends RefCounted
## The road's shape and look. The shape: piece() is the road's path through a
## cell, from the edge it comes in by to the edge it leaves by, rounding the
## turn at the centre (RoadNetwork.bend); enemy routes and the drawn road both
## follow it. The look: build_tiled() repeats a RoadStyle's meshes along those
## paths (road, bridge decks, ladders). build() is the old placeholder, kept
## for when no style is set: a ribbon on top of the terrain, running from cell
## centre to cell centre. Between two
## cells on different levels it follows the terrain: flat across each hex's
## core, then a ramp over the slope between them (see centre_line()). Ramps up
## or down a cliff are ladders, drawn in their own colour with rungs. Bridge
## decks (see RoadNetwork) are flat at their own height and drawn in the
## ladder's wood colour.
## Cell centres are used because they always lie inside their visible cell, and
## the line between two neighbours' centres never crosses a third cell.


## Pieces each flat part of a segment is cut into, so the ribbon follows the
## ground's bumps (see HexGrid.surface_offset()).
const FLAT_STEPS := 3
## Pieces the ramp between two levels is cut into. On a ladder every other
## piece is a rung.
const RAMP_STEPS := 8


## Height of a deck over the player's own road above that road, as a part of
## hex_size (decks over drops and water clear what's under them anyway).
const OVERPASS_CLEARANCE := 0.3


## What a stretch of road is, for which mesh it gets (see RoadStyle).
const KIND_ROAD := 0
const KIND_BRIDGE := 1
const KIND_LADDER := 2
## Points along the curve of a piece (see piece()), and along each straight
## part before and after it.
const CURVE_STEPS := 24
const STRAIGHT_STEPS := 8
## The point halfway along a piece (STRAIGHT_STEPS + half of CURVE_STEPS).
const MIDDLE := 20


## A spot on the ground of `hex`.
static func ground(grid: HexGrid, hex: Vector2i) -> RoadSpot:
	var spot := RoadSpot.new()
	spot.hex = hex
	spot.level = maxi(grid.get_height(hex), 0)
	return spot


## One point of a road's centre line: where it is, and how far it has gone
## from the first spot's height to the second's (0 to 1).
class LinePoint:
	var point: Vector2
	var blend: float
	## Part of a ladder's ramp.
	var climbing: bool
	## Part of a bridge deck.
	var deck := false

	func _init(p_point: Vector2, p_blend: float, p_climbing: bool) -> void:
		point = p_point
		blend = p_blend
		climbing = p_climbing


## The road's centre line from spot `from` to its neighbour `to`, in map-space
## X/Z, from one centre to the other: flat on `from`'s core, a ramp across the
## slope (or cliff) between the cores, flat on `to`'s core. Where the cores
## touch (the flat style), the ramp is a straight step up or down. A ladder
## (a cliff between two ground spots) is marked as climbing.
static func centre_line(grid: HexGrid, from: RoadSpot, to: RoadSpot) -> Array[LinePoint]:
	var a := _flat(grid, from.hex)
	var b := _flat(grid, to.hex)
	var climbing := not from.deck and not to.deck and absi(from.level - to.level) >= grid.cliff_levels
	# Where along the segment each core ends: core_size of the way to the edge,
	# which is halfway between the centres.
	var core_end := clampf(grid.core_size, 0.0, 1.0) * 0.5
	var points: Array[LinePoint] = []
	for i in FLAT_STEPS + 1:
		points.append(LinePoint.new(a.lerp(b, core_end * i / FLAT_STEPS), 0.0, false))
	if 1.0 - 2.0 * core_end < 0.001:
		# No slope between the cores: step straight to the other level.
		points.append(LinePoint.new(points[-1].point, 1.0, false))
		if climbing:
			points[-2].climbing = true
			points[-1].climbing = true
	else:
		points[-1].climbing = climbing
		for i in range(1, RAMP_STEPS + 1):
			var t := float(i) / RAMP_STEPS
			points.append(LinePoint.new(a.lerp(b, lerpf(core_end, 1.0 - core_end, t)), t,
					climbing))
	for i in range(1, FLAT_STEPS + 1):
		var s := lerpf(1.0 - core_end, 1.0, float(i) / FLAT_STEPS)
		points.append(LinePoint.new(a.lerp(b, s), 1.0, false))
	for point in points:
		point.deck = (from.deck and point.blend < 1.0) or (to.deck and point.blend > 0.0)
	return points


## Height of the road's centre line (without lift) at a point of it.
static func height_at(grid: HexGrid, from: RoadSpot, to: RoadSpot, point: Vector2, blend: float) -> float:
	return lerpf(from.height(grid, point), to.height(grid, point), blend)


## Builds a ribbon for road segments, each an Array [from, to] of RoadSpots, in
## map space. `width` and `lift` (height above the road) are in world units.
## `stubs`, each an Array [spot, direction] or [spot, direction, true], are
## short ends pointing out of a cell: to the edge of its flat core for open
## exits, or (with true) all the way to the cell's border, for exits that
## connect a site. Vertex colours carry `color`, and `ladder_color` on
## ladders (rungs a little darker); the material's albedo multiplies them.
static func build(grid: HexGrid, segments: Array, width: float, lift: float,
		color: Color = Color.WHITE, ladder_color: Color = Color.WHITE,
		stubs: Array = []) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var joints: Dictionary[RoadSpot, bool] = {}
	var half := width * 0.5
	var rung_color := ladder_color.darkened(0.35)

	for segment: Array in segments:
		var from: RoadSpot = segment[0]
		var to: RoadSpot = segment[1]
		var a := _flat(grid, from.hex)
		var b := _flat(grid, to.hex)
		var side := Vector2(b.y - a.y, a.x - b.x).normalized() * half
		var line := centre_line(grid, from, to)
		var rung := 0
		for i in line.size() - 1:
			var p0 := line[i]
			var p1 := line[i + 1]
			var piece_color := color
			if p0.climbing and p1.climbing:
				piece_color = rung_color if rung % 2 == 1 else ladder_color
				rung += 1
			elif p0.deck and p1.deck:
				piece_color = ladder_color
			_add_quad(vertices, colors, indices, piece_color,
					_on_line(grid, from, to, p0.point - side, p0, lift),
					_on_line(grid, from, to, p0.point + side, p0, lift),
					_on_line(grid, from, to, p1.point + side, p1, lift),
					_on_line(grid, from, to, p1.point - side, p1, lift))
		joints[from] = true
		joints[to] = true

	for stub: Array in stubs:
		var spot: RoadSpot = stub[0]
		var direction: int = stub[1]
		var to_border: bool = stub.size() > 2 and stub[2]
		var a := _flat(grid, spot.hex)
		var b := _flat(grid, spot.hex + HexGrid.DIRECTIONS[direction])
		var side := Vector2(b.y - a.y, a.x - b.x).normalized() * half
		# Out to the edge of the cell's flat core.
		var reach := 0.5 if to_border else minf(clampf(grid.core_size, 0.0, 1.0) * 0.5, 0.42)
		for i in FLAT_STEPS:
			var p0 := a.lerp(b, reach * i / FLAT_STEPS)
			var p1 := a.lerp(b, reach * (i + 1) / FLAT_STEPS)
			_add_quad(vertices, colors, indices, ladder_color if spot.deck else color,
					_on_spot(grid, p0 - side, spot, lift), _on_spot(grid, p0 + side, spot, lift),
					_on_spot(grid, p1 + side, spot, lift), _on_spot(grid, p1 - side, spot, lift))
		joints[spot] = true

	# A hexagon at every centre fills the gaps where segments meet at an angle.
	for spot: RoadSpot in joints:
		var center := _flat(grid, spot.hex)
		var joint_color := ladder_color if spot.deck else color
		var first := vertices.size()
		vertices.append(_on_spot(grid, center, spot, lift))
		colors.append(joint_color)
		for corner in 6:
			var angle := corner * PI / 3.0
			vertices.append(_on_spot(grid, center + Vector2(cos(angle), sin(angle)) * half,
					spot, lift))
			colors.append(joint_color)
		for corner in 6:
			indices.append_array([first, first + 1 + corner, first + 1 + (corner + 1) % 6])

	var mesh := ArrayMesh.new()
	if indices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var center := grid.axial_to_world(hex)
	return Vector2(center.x, center.z)


## A point on `spot`'s road at map-space X/Z `point`, `lift` above it.
static func _on_spot(grid: HexGrid, point: Vector2, spot: RoadSpot, lift: float) -> Vector3:
	return Vector3(point.x, spot.height(grid, point) + lift, point.y)


## `point`, beside the line point `along` of the segment from `from` to `to`,
## at that line point's height, `lift` above it.
static func _on_line(grid: HexGrid, from: RoadSpot, to: RoadSpot, point: Vector2,
		along: LinePoint, lift: float) -> Vector3:
	return Vector3(point.x, height_at(grid, from, to, point, along.blend) + lift, point.y)


## Two triangles in one colour. The road material draws both sides, so winding
## does not matter.
static func _add_quad(vertices: PackedVector3Array, colors: PackedColorArray,
		indices: PackedInt32Array, color: Color, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3) -> void:
	var first := vertices.size()
	vertices.append_array([a, b, c, d])
	for i in 4:
		colors.append(color)
	indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## One point of a road's path through a cell: where it is (map space, at the
## road's height) and what the road is there (KIND_*).
class PathPoint:
	var position: Vector3
	var kind := KIND_ROAD

	func _init(p_position: Vector3, p_kind: int) -> void:
		position = p_position
		kind = p_kind


## The road's path through `spot`: from where it comes in from `from` (the
## middle of their shared edge; the centre if null) to where it leaves for
## `to` (likewise), or to `end` if given (an open end's stub). Straight in
## from the edge, a curve round the centre (`bend`: 0 a sharp corner at the
## centre, 1 a curve across the whole cell), straight out. On each side the
## height ramps between the two cells like the ribbon's (see centre_line()):
## ladders where that's a cliff, bridge decks where either cell is a deck.
## Both cells on an edge give it the same point and height, so paths join up.
static func piece(grid: HexGrid, spot: RoadSpot, from: RoadSpot, to: RoadSpot, bend: float,
		end: Vector2 = Vector2.INF) -> Array[PathPoint]:
	var centre := _flat(grid, spot.hex)
	var start := (centre + _flat(grid, from.hex)) * 0.5 if from != null else centre
	var finish := end
	if finish == Vector2.INF:
		finish = (centre + _flat(grid, to.hex)) * 0.5 if to != null else centre
	var flat: Array[Vector2] = []
	var in_corner := centre + (start - centre) * bend
	var out_corner := centre + (finish - centre) * bend
	for i in STRAIGHT_STEPS:
		flat.append(start.lerp(in_corner, float(i) / STRAIGHT_STEPS))
	for i in CURVE_STEPS + 1:
		var t := float(i) / CURVE_STEPS
		var a := in_corner.lerp(centre, t)
		var b := centre.lerp(out_corner, t)
		flat.append(a.lerp(b, t))
	for i in range(1, STRAIGHT_STEPS + 1):
		flat.append(out_corner.lerp(finish, float(i) / STRAIGHT_STEPS))
	var core_end := clampf(grid.core_size, 0.0, 1.0) * 0.5
	var points: Array[PathPoint] = []
	for i in flat.size():
		var p := flat[i]
		# The first half ramps towards where the road came from, the second
		# towards where it goes.
		var other := from if i < MIDDLE else to
		var blend := 0.0
		if other != null:
			var towards := _flat(grid, other.hex) - centre
			var s := (p - centre).dot(towards) / towards.length_squared()
			if 1.0 - 2.0 * core_end < 0.001:
				# No slope between the cores (the flat style): a step at the edge.
				blend = 0.5 if s >= 0.499 else 0.0
			else:
				blend = clampf((s - core_end) / (1.0 - 2.0 * core_end), 0.0, 0.5)
				if grid.ramps_on_low_side:
					# All of the ramp on the lower cell, so the edge is at the
					# higher one's height and the road never cuts into its wall.
					var rise := other.height(grid, p) - spot.height(grid, p)
					if rise > 0.001:
						blend *= 2.0
					elif rise < -0.001:
						blend = 0.0
					blend = smoothstep(0.0, 1.0, blend)
		var height := spot.height(grid, p)
		var kind := KIND_ROAD
		if other != null and blend > 0.0:
			height = lerpf(height, other.height(grid, p), blend)
			if spot.deck or other.deck:
				kind = KIND_BRIDGE
			elif absi(spot.level - other.level) >= grid.cliff_levels:
				kind = KIND_LADDER
		elif spot.deck:
			kind = KIND_BRIDGE
		points.append(PathPoint.new(Vector3(p.x, height, p.y), kind))
	return points


## piece(), kept in `cache` (by what the path depends on) so each cell's path
## is only worked out once: the height of every point asks the terrain, which
## is slow in the smooth style. Whoever keeps the cache clears it when the
## terrain changes.
static func cached_piece(cache: Dictionary, grid: HexGrid, spot: RoadSpot, from: RoadSpot,
		to: RoadSpot, bend: float, end: Vector2 = Vector2.INF) -> Array[PathPoint]:
	var key := [_spot_key(spot), _spot_key(from), _spot_key(to), end, bend]
	var path: Array[PathPoint] = cache.get(key, [] as Array[PathPoint])
	if path.is_empty():
		path = piece(grid, spot, from, to, bend, end)
		cache[key] = path
	return path


static func _spot_key(spot: RoadSpot) -> Array:
	if spot == null:
		return []
	return [spot.hex, spot.level, spot.deck, spot.deck_y]


## The middle of a piece's path (see piece()): where things standing on the
## cell's road go.
static func piece_middle(points: Array[PathPoint]) -> Vector3:
	return points[MIDDLE].position


## A road cell and the paths through it (see piece()): one per cell after it
## and per stub; just the way in for a dead end.
class CellPaths:
	var spot: RoadSpot
	## The cell the road comes from (null for the first).
	var from: RoadSpot
	var paths: Array = []
	## Per path, whether it just ends (a stub or a dead end).
	var open_ends: Array[bool] = []


## Every cell of the road segments and stubs (as for build_tiled()) with its
## paths, in the order the cells first appear. `cache` as for cached_piece().
static func cell_paths(grid: HexGrid, segments: Array, stubs: Array, bend: float,
		cache: Dictionary = {}) -> Array[CellPaths]:
	var before: Dictionary[RoadSpot, RoadSpot] = {}
	var after: Dictionary[RoadSpot, Array] = {}
	var spots: Array[RoadSpot] = []
	var seen: Dictionary[RoadSpot, bool] = {}
	for segment: Array in segments:
		var from: RoadSpot = segment[0]
		var to: RoadSpot = segment[1]
		before[to] = from
		if not after.has(from):
			after[from] = []
		after[from].append(segment)
		for spot: RoadSpot in [from, to]:
			if not seen.has(spot):
				seen[spot] = true
				spots.append(spot)
	var ends: Dictionary[RoadSpot, Array] = {}
	for stub: Array in stubs:
		var spot: RoadSpot = stub[0]
		if not ends.has(spot):
			ends[spot] = []
		ends[spot].append(stub)
		if not seen.has(spot):
			seen[spot] = true
			spots.append(spot)
	var result: Array[CellPaths] = []
	for spot in spots:
		var entry := CellPaths.new()
		entry.spot = spot
		entry.from = before.get(spot)
		for segment: Array in after.get(spot, []):
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, segment[1], bend))
			entry.open_ends.append(false)
		for stub: Array in ends.get(spot, []):
			var direction: int = stub[1]
			var to_border: bool = stub.size() > 2 and stub[2]
			var centre := _flat(grid, spot.hex)
			var next := _flat(grid, spot.hex + HexGrid.DIRECTIONS[direction])
			var reach := 0.5 if to_border else minf(clampf(grid.core_size, 0.0, 1.0) * 0.5, 0.42)
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, null, bend,
					centre.lerp(next, reach)))
			entry.open_ends.append(true)
		if entry.paths.is_empty() and entry.from != null:
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, null, bend))
			entry.open_ends.append(true)
		result.append(entry)
	return result


## Builds the road from RoadStyle meshes: each road segment [from, to] (as for
## build()) is a link between two cells; every cell gets a piece (see piece())
## from the cell before it to each cell after it, and to each of its `stubs`
## ([spot, direction] or [spot, direction, true] to reach the cell's border,
## as for build()). Each stretch of one kind (road, bridge, ladder) has its
## style's mesh repeated along it, scaled to `width` across and stretched so
## whole copies fit. `style_of` gives each hex its RoadStyle. `lift` raises
## the road above the ground. One surface per mesh surface, with its material.
static func build_tiled(grid: HexGrid, segments: Array, stubs: Array, style_of: Callable,
		bend: float, width: float, lift: float) -> ArrayMesh:
	return tile_cells(grid, cell_paths(grid, segments, stubs, bend), style_of, width, lift)


## build_tiled() for paths already worked out by cell_paths().
static func tile_cells(grid: HexGrid, cells: Array[CellPaths], style_of: Callable, width: float,
		lift: float) -> ArrayMesh:
	var surfaces := {}
	var ribbons: Dictionary[RoadStyle, PaintedStrip] = {}
	for entry: CellPaths in cells:
		var style := style_of.call(entry.spot.hex) as RoadStyle
		if style == null or not style.is_complete():
			continue
		var ribbon: PaintedStrip = null
		if not style.painted.is_empty():
			if not ribbons.has(style):
				ribbons[style] = PaintedStrip.new()
			ribbon = ribbons[style]
		for n in entry.paths.size():
			# Forks' pieces overlap near where they share an edge: each a hair
			# higher, so they don't flicker.
			_tile_path(entry.paths[n], style, width, lift + n * 0.002 * grid.hex_size, surfaces,
					ribbon, grid.surface_y(_flat(grid, entry.spot.hex), entry.spot.level),
					entry.open_ends[n])
	var mesh := ArrayMesh.new()
	for style: RoadStyle in ribbons:
		ribbons[style].add_to(mesh, style)
	for key: Array in surfaces:
		var surface: Dictionary = surfaces[key]
		if (surface.indices as PackedInt32Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		if not (surface.uvs as PackedVector2Array).is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var source: Mesh = key[0]
		mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(key[1]))
	return mesh


## Repeats the style's meshes along a piece's path, one stretch of each kind
## at a time, into `surfaces` ([mesh, surface index] -> arrays).
## Plain road goes to `ribbon` instead when the style is painted; `ground` is
## the height of the cell under it, `open_end` whether the road ends there.
static func _tile_path(path: Array[PathPoint], style: RoadStyle, width: float, lift: float,
		surfaces: Dictionary, ribbon: PaintedStrip = null, ground := 0.0, open_end := false) -> void:
	var start := 0
	while start < path.size() - 1:
		# A stretch: the following steps of the same kind (a step takes the
		# kind of whichever end isn't plain road).
		var kind := _step_kind(path, start)
		var stop := start + 1
		while stop < path.size() - 1 and _step_kind(path, stop) == kind:
			stop += 1
		var line := PackedVector3Array()
		for i in range(start, stop + 1):
			var point := path[i].position + Vector3.UP * lift
			# A curve with no straight parts (bend 1) repeats its ends.
			if line.is_empty() or line[-1].distance_squared_to(point) > 1e-10:
				line.append(point)
		if kind == KIND_ROAD and ribbon != null:
			ribbon.add_line(line, width, ground + lift, open_end and stop == path.size() - 1)
		else:
			_tile_line(line, style.mesh_for(kind), style, style.width_for(kind, width), surfaces)
		start = stop


## A painted road's geometry: a flat strip along the road, and earth banks
## under it where it ramps up off the ground.
class PaintedStrip:
	## The strip's open ends fade out over this much of its width.
	const END_FADE := 0.8
	## How far a bank spreads at its foot, for each unit of height.
	const BANK_SLOPE := 0.45

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var bank := SurfaceTool.new()
	var has_bank := false

	func _init() -> void:
		bank.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add_line(line: PackedVector3Array, width: float, ground: float, fades: bool) -> void:
		var points := _simplified(line)
		if points.size() < 2:
			return
		if fades:
			# A point where the fade starts.
			var last := points[-1]
			var before := points[-2]
			var length := before.distance_to(last)
			if length > END_FADE * width:
				points.insert(points.size() - 1, last.lerp(before, END_FADE * width / length))
		var first := vertices.size()
		var sides := PackedVector3Array()
		for i in points.size():
			var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
			var side := Vector3(-along.z, 0.0, along.x).normalized() * width * 0.5
			sides.append(side)
			var alpha := 0.0 if fades and i == points.size() - 1 else 1.0
			var up := side.cross(along).normalized()
			for x: float in [-1.0, 1.0]:
				vertices.append(points[i] + side * x)
				normals.append(up if up.y > 0.0 else -up)
				uvs.append(Vector2(x, 0.0))
				colors.append(Color(1.0, 1.0, 1.0, alpha))
		for i in points.size() - 1:
			var a := first + i * 2
			for corner: int in [a, a + 2, a + 1, a + 1, a + 2, a + 3]:
				indices.append(corner)
			_add_bank(points[i], points[i + 1], sides[i], sides[i + 1], ground)

	## The earth between the strip and the ground, for one step of it.
	func _add_bank(a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, ground: float) -> void:
		var rise_a := a.y - ground
		var rise_b := b.y - ground
		if maxf(rise_a, rise_b) < 0.01:
			return
		has_bank = true
		var under := Vector3.DOWN * 0.01
		_quad(a - side_a + under, b - side_b + under, a + side_a + under, b + side_b + under)
		for sign: float in [-1.0, 1.0]:
			var foot_a := a + side_a * sign + side_a.normalized() * sign * rise_a * BANK_SLOPE
			var foot_b := b + side_b * sign + side_b.normalized() * sign * rise_b * BANK_SLOPE
			foot_a.y = ground - 0.1
			foot_b.y = ground - 0.1
			if sign < 0.0:
				_quad(foot_a, foot_b, a + side_a * sign + under, b + side_b * sign + under)
			else:
				_quad(a + side_a * sign + under, b + side_b * sign + under, foot_a, foot_b)

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-12:
			normal = (d - b).cross(b - a)
		normal = normal.normalized()
		for point: Vector3 in [a, b, c, c, b, d]:
			bank.set_normal(normal)
			bank.add_vertex(point)

	## The line without the points in the middle of straight stretches.
	static func _simplified(line: PackedVector3Array) -> PackedVector3Array:
		var kept := PackedVector3Array()
		for i in line.size():
			if i > 0 and i < line.size() - 1 \
					and kept[-1].direction_to(line[i]).dot(line[i].direction_to(line[i + 1])) > 0.9995:
				continue
			kept.append(line[i])
		return kept

	func add_to(mesh: ArrayMesh, style: RoadStyle) -> void:
		if indices.is_empty():
			return
		if has_bank:
			bank.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, style.bank_material)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		for material in style.painted:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func _step_kind(path: Array[PathPoint], i: int) -> int:
	return path[i + 1].kind if path[i].kind == KIND_ROAD else path[i].kind


## Repeats `mesh` along the polyline `line`: across is the mesh's X, scaled
## to `width`; its Z runs along the line, whole copies stretched to fit.
static func _tile_line(line: PackedVector3Array, mesh: Mesh, style: RoadStyle, width: float,
		surfaces: Dictionary) -> void:
	if mesh == null or line.size() < 2:
		return
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		lengths.append(lengths[-1] + line[i - 1].distance_to(line[i]))
	var total := lengths[-1]
	if total < 1e-4:
		return
	# Directions at each point: the average of the steps either side, so the
	# copies bend smoothly.
	var tangents := PackedVector3Array()
	for i in line.size():
		var back := line[maxi(i - 1, 0)]
		var ahead := line[mini(i + 1, line.size() - 1)]
		var tangent := (ahead - back).normalized()
		tangents.append(tangent if tangent != Vector3.ZERO else (tangents[-1] if i > 0 else Vector3.FORWARD))
	var box := mesh.get_aabb()
	var scale := width / maxf(box.size.x, 1e-4)
	var piece_length := (style.tile_length * width) if style.tile_length > 0.0 else box.size.z * scale
	var copies := maxi(roundi(total / maxf(piece_length, 1e-4)), 1)
	var along := total / copies
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] \
				if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var source_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] \
				if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] \
				if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if source_indices.is_empty():
			for i in source_vertices.size():
				source_indices.append(i)
		var key := [mesh, s]
		if not surfaces.has(key):
			surfaces[key] = {vertices = PackedVector3Array(), normals = PackedVector3Array(),
					uvs = PackedVector2Array(), indices = PackedInt32Array()}
		var surface: Dictionary = surfaces[key]
		var vertices: PackedVector3Array = surface.vertices
		var normals: PackedVector3Array = surface.normals
		var uvs: PackedVector2Array = surface.uvs
		var indices: PackedInt32Array = surface.indices
		for copy in copies:
			var first := vertices.size()
			for v in source_vertices.size():
				var local := source_vertices[v]
				var u := clampf((local.z - box.position.z) / maxf(box.size.z, 1e-4), 0.0, 1.0)
				var frame := _frame_at(line, lengths, tangents, (copy + u) * along)
				var origin: Vector3 = frame[0]
				var side: Vector3 = frame[1]
				var up: Vector3 = frame[2]
				var forward: Vector3 = frame[3]
				vertices.append(origin + side * (local.x * scale) + up * (local.y * scale))
				if source_normals.size() == source_vertices.size():
					var n := source_normals[v]
					normals.append((side * n.x + up * n.y + forward * n.z).normalized())
				else:
					normals.append(up)
				if source_uvs.size() == source_vertices.size():
					uvs.append(source_uvs[v])
			for index in source_indices:
				indices.append(first + index)
		surface.vertices = vertices
		surface.normals = normals
		surface.uvs = uvs
		surface.indices = indices


## Where along the polyline `distance` is: [point, side, up, forward]. Side
## stays level (the road never leans sideways); up and forward tilt with the
## slope.
static func _frame_at(line: PackedVector3Array, lengths: PackedFloat32Array,
		tangents: PackedVector3Array, distance: float) -> Array:
	var low := 0
	var high := lengths.size() - 1
	while high - low > 1:
		var mid := (low + high) / 2
		if lengths[mid] <= distance:
			low = mid
		else:
			high = mid
	var span := maxf(lengths[high] - lengths[low], 1e-6)
	var t := clampf((distance - lengths[low]) / span, 0.0, 1.0)
	var point := line[low].lerp(line[high], t)
	var forward := tangents[low].lerp(tangents[high], t).normalized()
	var level := Vector3(forward.x, 0.0, forward.z)
	if level.length_squared() < 1e-8:
		# Straight up or down (a ladder in the flat style): across stays as it
		# was beside the step.
		level = Vector3(line[high].x - line[low].x, 0.0, line[high].z - line[low].z)
		if level.length_squared() < 1e-8:
			level = Vector3.FORWARD
	level = level.normalized()
	var side := Vector3(level.z, 0.0, -level.x)
	var up := forward.cross(side).normalized()
	return [point, side, up, forward]
