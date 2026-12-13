class_name HexTerrain
extends RefCounted
## Builds the terrain mesh from the hex grid, board-game style: every hex has a
## flat top at its level, and the difference to each neighbour decides what
## stands between them:
## - 1 level: one step, right on the border.
## - 2 levels: two steps, with a narrow ledge at the middle level between them
##   (half of it on each hex).
## - style.cliff_levels or more: one cliff wall on the border.
## Edges where a piece drops to something lower can get a rounded bevel.
##
## Everything is made of flat pieces (hex tops and ledges). Each piece is built
## on its own, then walls fill every height difference along the lines where
## pieces meet, so the surface is closed whatever the levels. A hex's pieces
## only depend on it and its neighbours, so chunks can be rebuilt on their own.
##
## Usage: build_chunk(grid, hexes, style) for each chunk's hexes; only reads the
## grid, so worker threads can build several chunks at once.

## What a vertex belongs to, for the terrain shader (in UV.x).
const KIND_GROUND := 0.0
const KIND_WALL := 1.0
const KIND_CLIFF := 2.0
const KIND_BEACH := 3.0

const EPSILON := 1e-4


## How the terrain looks. Distances are in world units.
class Style:
	## Height of one level (HexGrid.height_step).
	var level_height := 1.0
	## How far below 0 the sea floor (level 0) is; walls at the map's edge reach
	## down to it too.
	var base_depth := 1.0
	## Width of the ledge on a two-level step.
	var ledge_width := 0.5
	## Size of the rounded edge where a piece drops to something lower. 0: sharp.
	var bevel := 0.0
	var bevel_segments := 1
	## Walls this many levels tall or taller are cliffs.
	var cliff_levels := 3
	## One colour per level (index = level, 0 unused), linear. Empty: top_color.
	var level_colors := PackedColorArray()
	var top_color := Color.WHITE
	var wall_color := Color.GRAY
	var cliff_color := Color.DIM_GRAY
	## Level 0, the sea floor, base_depth below 0.
	var floor_color := Color(0.5, 0.47, 0.36)
	## 0..1: walls are this much darker than the level they belong to.
	var wall_darkening := 0.3
	## 0..1: darkens walls towards their foot.
	var wall_shade := 0.3
	## Terraced style only (see HexTerraces).
	## Share of the hex its flat core covers; the rest is bridges and corners.
	var core_size := 0.8
	## Flat steps per level on a slope.
	var terraces := 2
	## Pieces each core edge is split into, and how far their points are pushed
	## sideways by wobble_noise.
	var edge_segments := 3
	var edge_wobble := 0.0
	var wobble_noise: Noise
	## Rings a hex's flat core is cut into, so the ground's bumps have points
	## to move (terraced style).
	var surface_rings := 1

	func color_of(level: int) -> Color:
		if level <= 0:
			return floor_color
		return level_colors[level] if level < level_colors.size() else top_color


class MeshData:
	## add_triangle()'s "no marks given".
	const NO_MARKS := Vector3(-1.0, -1.0, -1.0)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()

	func to_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if vertices.is_empty():
			return mesh
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	## A triangle in the given order, which must wind clockwise seen from its
	## front (Godot's front faces), flat shaded. `marks` goes in each vertex's
	## UV.y for the shader: on ground, 1 at the top edge of a cliff (for the
	## rim); on cliffs, how far up the face (0 at the foot, 1 at the top).
	## Left out: 0 on ground, 1 on walls and cliffs, so neither shows.
	func add_triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color,
			kind: float, marks: Vector3 = NO_MARKS) -> void:
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 1e-12:
			return
		normal = -normal.normalized()
		if marks == NO_MARKS:
			marks = Vector3.ZERO if kind == HexTerrain.KIND_GROUND else Vector3.ONE
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		for i in 3:
			normals.append(normal)
			uvs.append(Vector2(kind, marks[i]))
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	## A triangle facing `facing` (any vector on its front side), flat shaded.
	func triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color,
			kind: float, facing: Vector3) -> void:
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 1e-12:
			return
		# Godot's front faces wind clockwise, which puts this cross product on
		# their back.
		if normal.dot(facing) > 0.0:
			var swap := b
			b = c
			c = swap
			var swap_color := cb
			cb = cc
			cc = swap_color
			normal = -normal
		normal = -normal.normalized()
		var uv := Vector2(kind, 0.0 if kind == HexTerrain.KIND_GROUND else 1.0)
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		for i in 3:
			normals.append(normal)
			uvs.append(uv)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)


## A flat piece of terrain inside one hex: a convex polygon (counter-clockwise
## in X/Z) at one height, with a rounded bevel along the edges that drop.
class Piece:
	var points := PackedVector2Array()
	var level := 0
	var height := 0.0
	## False: only something for walls to reach down to. (Every piece is drawn
	## now that level 0 is the sea floor; up for removal in the cleanup.)
	var drawn := true
	## Per edge (edge k runs from point k to point k + 1): 1 if bevelled.
	var bevelled := PackedByteArray()
	## Ring r of the bevel: the polygon moved in by the bevel's r-th offset on
	## bevelled edges. Ring 0 is `points`, the last ring is the flat top.
	var rings: Array[PackedVector2Array] = []
	var ring_heights := PackedFloat32Array()

	func _init(p_points: PackedVector2Array, p_level: int, p_height: float) -> void:
		points = p_points
		level = p_level
		height = p_height
		bevelled.resize(points.size())

	## Works out the bevel rings. Call after setting `bevelled`.
	func shape(bevel: float, segments: int) -> void:
		rings.clear()
		rings.append(points)
		ring_heights = PackedFloat32Array([height])
		if bevel <= 0.0 or not bevelled.has(1):
			return
		# Never more than about half the piece's width, or the rings fold.
		bevel = minf(bevel, 0.45 * HexTerrain._inner_size(points))
		var count := maxi(segments, 1)
		var offsets := PackedFloat32Array()
		rings.clear()
		ring_heights = PackedFloat32Array()
		for r in count + 1:
			var angle := PI * 0.5 * r / count
			offsets.resize(points.size())
			for k in points.size():
				offsets[k] = bevel * (1.0 - cos(angle)) if bevelled[k] == 1 else 0.0
			rings.append(HexTerrain._offset_polygon(points, offsets))
			ring_heights.append(height - bevel + bevel * sin(angle))

	## The surface along edge `edge`, from its start to its end: [point, height]
	## pairs. Bevelled edges sit at the bevel's foot; a plain edge rises from
	## the foot to the top where a bevelled neighbour edge meets it.
	func edge_profile(edge: int) -> Array:
		var count := points.size()
		var next := (edge + 1) % count
		var last := rings.size() - 1
		var profile: Array = []
		if bevelled[edge] == 1:
			profile.append([points[edge], ring_heights[0]])
			profile.append([points[next], ring_heights[0]])
			return profile
		var before := bevelled[(edge - 1 + count) % count] == 1
		var after := bevelled[next] == 1
		for r in last + 1:
			if before or r == last:
				profile.append([rings[r][edge], ring_heights[r] if before else height])
		for r in range(last, -1, -1):
			if after or r == last:
				profile.append([rings[r][next], ring_heights[r] if after else height])
		return profile

	func add_faces(data: MeshData, color: Color) -> void:
		if not drawn:
			return
		var top: PackedVector2Array = rings[-1]
		var y := ring_heights[-1]
		for i in range(1, top.size() - 1):
			data.triangle(_at(top[0], y), _at(top[i], y), _at(top[i + 1], y),
					color, color, color, KIND_GROUND, Vector3.UP)
		for r in rings.size() - 1:
			var outer := rings[r]
			var inner := rings[r + 1]
			var y0 := ring_heights[r]
			var y1 := ring_heights[r + 1]
			for k in points.size():
				if bevelled[k] == 0:
					continue
				var k1 := (k + 1) % points.size()
				var a := _at(outer[k], y0)
				var b := _at(outer[k1], y0)
				var c := _at(inner[k1], y1)
				var d := _at(inner[k], y1)
				var edge := points[k1] - points[k]
				var out := Vector3(edge.y, 0.0, -edge.x) + Vector3.UP * 0.01
				data.triangle(a, b, c, color, color, color, KIND_GROUND, out)
				data.triangle(a, c, d, color, color, color, KIND_GROUND, out)

	static func _at(point: Vector2, y: float) -> Vector3:
		return Vector3(point.x, y, point.y)


## One hex's corners and pieces.
class Layout:
	var hex := Vector2i.ZERO
	var level := 0
	var height := 0.0
	## Corner k at 60 * k degrees from +X towards +Z; edge k (corner k to k + 1)
	## faces HexGrid.DIRECTIONS[k].
	var corners := PackedVector2Array()
	## Neighbour level per edge, -1 for none (the map's edge).
	var neighbour_levels := PackedInt32Array()
	## Per edge: 1 where the neighbour is two levels away (a ledge runs along it).
	var ledged := PackedByteArray()
	var top: Piece
	## Per edge: the ledge piece along it, or null.
	var ledges: Array[Piece] = []


## Builds the mesh data of these hexes (all of a chunk's). Neighbouring chunks
## can be built separately: walls on the border between two hexes belong to the
## hex on one side only.
static func build_chunk(grid: HexGrid, hexes: Array, style: Style) -> MeshData:
	var data := MeshData.new()
	var layouts := {}
	for hex: Vector2i in hexes:
		var layout := _layout_of(grid, hex, style, layouts)
		if layout == null:
			continue
		var top_color := style.color_of(layout.level)
		layout.top.add_faces(data, top_color)
		for k in 6:
			var ledge := layout.ledges[k]
			if ledge != null:
				ledge.add_faces(data, style.color_of(ledge.level))
		_add_inner_walls(data, layout, style)
		for k in 6:
			var other := hex + HexGrid.DIRECTIONS[k]
			if k < 3 or not grid.has_hex(other):
				_add_border_wall(data, grid, layout, k, style, layouts)
	return data


## The flat top of a hex as built (inside its ledges), in map space X/Z.
static func top_polygon(grid: HexGrid, hex: Vector2i, style: Style) -> PackedVector2Array:
	var layout := _layout_of(grid, hex, style, {})
	return layout.top.points if layout != null else PackedVector2Array()


static func _layout_of(grid: HexGrid, hex: Vector2i, style: Style, cache: Dictionary) -> Layout:
	if cache.has(hex):
		return cache[hex]
	if not grid.has_hex(hex):
		return null
	var layout := Layout.new()
	layout.hex = hex
	layout.level = maxi(grid.get_height(hex), 0)
	layout.height = _height_of(layout.level, style)
	layout.corners = grid.corners_2d(hex)
	layout.neighbour_levels.resize(6)
	layout.ledged.resize(6)
	var insets := PackedFloat32Array()
	insets.resize(6)
	for k in 6:
		var other := hex + HexGrid.DIRECTIONS[k]
		var level := maxi(grid.get_height(other), 0) if grid.has_hex(other) else -1
		layout.neighbour_levels[k] = level
		if level >= 0 and absi(level - layout.level) == 2:
			layout.ledged[k] = 1
			insets[k] = style.ledge_width * 0.5

	var top_points := _offset_polygon(layout.corners, insets)
	layout.top = Piece.new(top_points, layout.level, layout.height)
	layout.ledges.resize(6)
	for k in 6:
		if layout.ledged[k] == 0:
			continue
		var k1 := (k + 1) % 6
		var middle := (layout.level + layout.neighbour_levels[k]) / 2
		layout.ledges[k] = Piece.new(PackedVector2Array([layout.corners[k], layout.corners[k1],
				top_points[k1], top_points[k]]), middle, _height_of(middle, style))

	# Bevel where a piece drops to something lower.
	if style.bevel > 0.0 and layout.level > 0:
		for k in 6:
			var below: float
			if layout.ledged[k] == 1:
				below = layout.ledges[k].height
			elif layout.neighbour_levels[k] < 0:
				below = -style.base_depth
			else:
				below = _height_of(layout.neighbour_levels[k], style)
			layout.top.bevelled[k] = 1 if below < layout.height - EPSILON else 0
	layout.top.shape(style.bevel, style.bevel_segments)
	for k in 6:
		var ledge := layout.ledges[k]
		if ledge == null:
			continue
		if style.bevel > 0.0:
			# Edge 2 faces this hex's top; edges 1 and 3 run along the
			# neighbouring borders (or meet the next ledge).
			ledge.bevelled[2] = 1 if layout.height < ledge.height - EPSILON else 0
			for side: int in [1, 3]:
				var across_edge := (k + 1) % 6 if side == 1 else (k + 5) % 6
				var across: float
				if layout.ledged[across_edge] == 1:
					across = layout.ledges[across_edge].height
				elif layout.neighbour_levels[across_edge] < 0:
					across = -style.base_depth
				else:
					across = _height_of(layout.neighbour_levels[across_edge], style)
				ledge.bevelled[side] = 1 if across < ledge.height - EPSILON else 0
		ledge.shape(style.bevel, style.bevel_segments)
	cache[hex] = layout
	return layout


static func _height_of(level: int, style: Style) -> float:
	return level * style.level_height if level > 0 else -style.base_depth


## Walls inside a hex: between its top and its ledges, and between two ledges
## that meet at a corner.
static func _add_inner_walls(data: MeshData, layout: Layout, style: Style) -> void:
	for k in 6:
		var ledge := layout.ledges[k]
		if ledge == null:
			continue
		var k1 := (k + 1) % 6
		var top_points := layout.top.points
		_fill(data, top_points[k], top_points[k1], _profile(layout.top, k),
				_reversed(_profile(ledge, 2)), style)
		var next_ledge := layout.ledges[k1]
		if next_ledge != null:
			_fill(data, layout.corners[k1], top_points[k1], _profile(ledge, 1),
					_reversed(_profile(next_ledge, 3)), style)


## The wall along border `edge` of a hex, between its side and its neighbour's.
static func _add_border_wall(data: MeshData, grid: HexGrid, layout: Layout, edge: int,
		style: Style, cache: Dictionary) -> void:
	var start := layout.corners[edge]
	var end := layout.corners[(edge + 1) % 6]
	var near := _border_profile(layout, edge)
	var far: Array
	var other := _layout_of(grid, layout.hex + HexGrid.DIRECTIONS[edge], style, cache)
	if other == null:
		far = [[start, -style.base_depth, 0], [end, -style.base_depth, 0]]
	else:
		far = _reversed(_border_profile(other, (edge + 3) % 6))
	_fill(data, start, end, near, far, style)


## A hex's surface along its border `edge`, from corner `edge` to the next:
## [point, height, level] triples, possibly from several pieces.
static func _border_profile(layout: Layout, edge: int) -> Array:
	if layout.ledged[edge] == 1:
		return _profile(layout.ledges[edge], 0)
	var profile: Array = []
	var before := layout.ledges[(edge + 5) % 6]
	if before != null:
		profile.append_array(_profile(before, 1))
	profile.append_array(_profile(layout.top, edge))
	var after := layout.ledges[(edge + 1) % 6]
	if after != null:
		profile.append_array(_profile(after, 3))
	return profile


static func _profile(piece: Piece, edge: int) -> Array:
	var profile: Array = []
	for pair: Array in piece.edge_profile(edge):
		profile.append([pair[0], pair[1], piece.level])
	return profile


static func _reversed(profile: Array) -> Array:
	var result := profile.duplicate()
	result.reverse()
	return result


## Fills the height difference between two surfaces that meet along the line
## start -> end with walls. `near` lies to the left of the line, `far` to the
## right; both are [point, height, level] lists along it, from start to end,
## and may jump (two entries at one point).
static func _fill(data: MeshData, start: Vector2, end: Vector2, near: Array, far: Array,
		style: Style) -> void:
	var direction := end - start
	var length_squared := direction.length_squared()
	if length_squared < 1e-10:
		return
	var near_t := _to_line(near, start, direction, length_squared)
	var far_t := _to_line(far, start, direction, length_squared)
	var cuts := PackedFloat32Array()
	for entry: Array in near_t + far_t:
		cuts.append(entry[0])
	cuts.sort()
	# Points to the right of the line: towards `far`.
	var right := Vector3(direction.y, 0.0, -direction.x)
	for i in cuts.size() - 1:
		var a := cuts[i]
		var b := cuts[i + 1]
		if b - a < 1e-5:
			continue
		var middle := (a + b) * 0.5
		var near_segment := _segment_at(near_t, middle)
		var far_segment := _segment_at(far_t, middle)
		if near_segment.is_empty() or far_segment.is_empty():
			continue
		var near_a := _height_on(near_segment, a)
		var near_b := _height_on(near_segment, b)
		var far_a := _height_on(far_segment, a)
		var far_b := _height_on(far_segment, b)
		var gap_a := near_a - far_a
		var gap_b := near_b - far_b
		if gap_a * gap_b < 0.0:
			# The surfaces cross: split there.
			var cross := a + (b - a) * gap_a / (gap_a - gap_b)
			_wall_piece(data, start, direction, a, cross, near_a, _height_on(near_segment, cross),
					far_a, _height_on(far_segment, cross), near_segment, far_segment, right, style)
			_wall_piece(data, start, direction, cross, b, _height_on(near_segment, cross), near_b,
					_height_on(far_segment, cross), far_b, near_segment, far_segment, right, style)
		else:
			_wall_piece(data, start, direction, a, b, near_a, near_b, far_a, far_b,
					near_segment, far_segment, right, style)


static func _wall_piece(data: MeshData, start: Vector2, direction: Vector2, a: float, b: float,
		near_a: float, near_b: float, far_a: float, far_b: float, near_segment: Array,
		far_segment: Array, right: Vector3, style: Style) -> void:
	var near_high := near_a + near_b > far_a + far_b
	var high_a := maxf(near_a, far_a)
	var high_b := maxf(near_b, far_b)
	var low_a := minf(near_a, far_a)
	var low_b := minf(near_b, far_b)
	if high_a - low_a < EPSILON and high_b - low_b < EPSILON:
		return
	var level: int = near_segment[4] if near_high else far_segment[4]
	var span := maxf(high_a - low_a, high_b - low_b)
	var cliff := span >= (style.cliff_levels - 0.01) * style.level_height
	var color := style.cliff_color if cliff \
			else style.color_of(level).lerp(style.wall_color, 0.5).darkened(style.wall_darkening)
	var foot := color.darkened(style.wall_shade)
	var kind := KIND_CLIFF if cliff else KIND_WALL
	var pa := start + direction * a
	var pb := start + direction * b
	var facing := right if near_high else -right
	var top_a := Vector3(pa.x, high_a, pa.y)
	var top_b := Vector3(pb.x, high_b, pb.y)
	var bottom_a := Vector3(pa.x, low_a, pa.y)
	var bottom_b := Vector3(pb.x, low_b, pb.y)
	data.triangle(bottom_a, bottom_b, top_b, foot, foot, color, kind, facing)
	data.triangle(bottom_a, top_b, top_a, foot, color, color, kind, facing)


## Profile entries as [t along the line, height, level], t from 0 to 1.
static func _to_line(profile: Array, start: Vector2, direction: Vector2, length_squared: float) -> Array:
	var result: Array = []
	for entry: Array in profile:
		var point: Vector2 = entry[0]
		result.append([clampf((point - start).dot(direction) / length_squared, 0.0, 1.0),
				entry[1], entry[2]])
	return result


## The stretch of a profile covering t: [t0, h0, t1, h1, level], or [] if none.
static func _segment_at(profile: Array, t: float) -> Array:
	for i in profile.size() - 1:
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		if a[0] <= t and t <= b[0] and b[0] - a[0] > 1e-6:
			return [a[0], a[1], b[0], b[1], a[2]]
	return []


static func _height_on(segment: Array, t: float) -> float:
	var span: float = segment[2] - segment[0]
	return lerpf(segment[1], segment[3], (t - segment[0]) / span)


## A convex polygon (counter-clockwise) with each edge k moved inwards by
## offsets[k]. Corners where neither edge moves stay exactly where they were.
static func _offset_polygon(points: PackedVector2Array, offsets: PackedFloat32Array) -> PackedVector2Array:
	var count := points.size()
	var result := PackedVector2Array()
	result.resize(count)
	for k in count:
		var previous := (k - 1 + count) % count
		if offsets[previous] == 0.0 and offsets[k] == 0.0:
			result[k] = points[k]
			continue
		var a_dir := points[k] - points[previous]
		var b_dir := points[(k + 1) % count] - points[k]
		var a_point := points[previous] + _inward(a_dir) * offsets[previous]
		var b_point := points[k] + _inward(b_dir) * offsets[k]
		var hit: Variant = Geometry2D.line_intersects_line(a_point, a_dir, b_point, b_dir)
		result[k] = hit if hit != null else points[k]
	return result


## Unit normal pointing into a counter-clockwise polygon from an edge going
## along `direction`.
static func _inward(direction: Vector2) -> Vector2:
	return Vector2(-direction.y, direction.x).normalized()


## About the polygon's narrowest width: twice its area over its perimeter.
static func _inner_size(points: PackedVector2Array) -> float:
	var area := 0.0
	var perimeter := 0.0
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		area += a.cross(b) * 0.5
		perimeter += a.distance_to(b)
	return 2.0 * absf(area) / maxf(perimeter, 1e-6)
