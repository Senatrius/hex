extends RefCounted
class_name TerrainGenerator

const TAUBIN_SHRINK: float = 0.5
const TAUBIN_INFLATE: float = -0.53

static func extract_outlines(grid: HexGrid, level: int) -> Array[PackedVector2Array]:
	var next_corner: Dictionary[Vector2i, Vector2i] = {}

	for hex: Vector2i in grid.heights:
		if grid.heights[hex] < level:
			continue

		for direction in 6:
			if grid.get_height(grid.neighbour(hex, direction)) >= level:
				continue

			var start := grid.corner_key(hex, direction)
			var end := grid.corner_key(hex, (direction + 1) % 6)
			next_corner[start] = end

	var loops: Array[PackedVector2Array] = []

	for first: Vector2i in next_corner.keys():
		if not next_corner.has(first):
			continue

		var loop := PackedVector2Array()
		var corner := first

		while next_corner.has(corner):
			loop.append(grid.corner_to_world(corner))
			var next: Vector2i = next_corner[corner]
			next_corner.erase(corner)
			corner = next

		loops.append(loop)

	return loops

static func build_terrain(grid: HexGrid, outlines: Array, bevel_size: float,
		bevel_segments: int, top_color: Color, wall_color: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_geometry := false

	for level in range(1, outlines.size()):
		var top := grid.level_to_y(level)
		var has_bottom_bevel := level > 1
		var bottom := grid.level_to_y(level - 1) if has_bottom_bevel else -grid.height_step
		var bevel := minf(bevel_size, grid.height_step * 0.5)
		var profile := _slab_profile(top, bottom, bevel, bevel_segments, has_bottom_bevel, top_color, wall_color)

		var top_loops: Array[PackedVector2Array] = []

		for loop: PackedVector2Array in outlines[level]:
			var normals := _outline_normals(loop)
			var widths := _bevel_widths(loop, bevel)

			_add_slab_side(surface, loop, normals, widths, bevel, profile)
			top_loops.append(loop)

			has_geometry = true

		_add_top_face(surface, top_loops, top, top_color)

	if not has_geometry:
		return ArrayMesh.new()

	surface.index()
	return surface.commit()

static func _slab_profile(top: float, bottom: float, bevel: float, segments: int, has_bottom_bevel: bool, top_color: Color, wall_color: Color) -> Array:
	var strips: Array = []
	var wall_bottom := bottom
	var wall_top := top - bevel

	if has_bottom_bevel and bevel > 0.0:
		wall_bottom = bottom + bevel
		strips.append(_bevel_arc(0.0, wall_bottom, bevel, -PI * 0.5, 0.0, segments, wall_color))

	strips.append([[bevel, wall_bottom, 0.0, wall_color], [bevel, wall_top, 0.0, wall_color]])

	if bevel > 0.0:
		strips.append(_bevel_arc(0.0, wall_top, bevel, 0.0, PI * 0.5, segments, top_color))

	return strips

static func _bevel_arc(center_offset: float, center_y: float, radius: float, from: float, to: float, segments: int, color: Color) -> Array:
	var rings: Array = []
	var steps := maxi(segments, 1)

	for i in steps + 1:
		var angle := lerpf(from, to, float(i) / steps)

		rings.append([center_offset + cos(angle) * radius, center_y + sin(angle) * radius,
				angle, color])

	return rings

static func _add_slab_side(surface: SurfaceTool, loop: PackedVector2Array, normals: PackedVector2Array, widths: PackedFloat32Array, bevel: float, profile: Array) -> void:
	var squeeze := PackedFloat32Array()

	squeeze.resize(loop.size())
	for i in loop.size():
		squeeze[i] = widths[i] / bevel if bevel > 0.0 else 1.0

	var count := loop.size()

	for strip: Array in profile:
		for r in strip.size() - 1:
			var low: Array = strip[r]
			var high: Array = strip[r + 1]

			for i in count:
				var j := (i + 1) % count
				var low_a := _ring_vertex(loop, normals, squeeze, i, low)
				var low_b := _ring_vertex(loop, normals, squeeze, j, low)
				var high_a := _ring_vertex(loop, normals, squeeze, i, high)
				var high_b := _ring_vertex(loop, normals, squeeze, j, high)

				_add_vertex(surface, high_a, _ring_normal(normals, i, high), high[3])
				_add_vertex(surface, low_b, _ring_normal(normals, j, low), low[3])
				_add_vertex(surface, high_b, _ring_normal(normals, j, high), high[3])
				_add_vertex(surface, high_a, _ring_normal(normals, i, high), high[3])
				_add_vertex(surface, low_a, _ring_normal(normals, i, low), low[3])
				_add_vertex(surface, low_b, _ring_normal(normals, j, low), low[3])

static func _ring_vertex(loop: PackedVector2Array, normals: PackedVector2Array, squeeze: PackedFloat32Array, i: int, ring: Array) -> Vector3:
	var point: Vector2 = loop[i] + normals[i] * float(ring[0]) * squeeze[i]

	return Vector3(point.x, ring[1], point.y)

static func _ring_normal(normals: PackedVector2Array, i: int, ring: Array) -> Vector3:
	var angle: float = ring[2]

	return Vector3(normals[i].x * cos(angle), sin(angle), normals[i].y * cos(angle))

static func _add_top_face(surface: SurfaceTool, loops: Array[PackedVector2Array], y: float, color: Color) -> void:
	var triangles := PolygonFill.triangulate(loops)

	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]

		if (b - a).cross(c - a) < 0.0:
			var swap := b
			b = c
			c = swap

		for point in [a, b, c]:
			_add_vertex(surface, Vector3(point.x, y, point.y), Vector3.UP, color)


static func _add_vertex(surface: SurfaceTool, vertex: Vector3, normal: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.set_normal(normal)
	surface.add_vertex(vertex)

static func _outline_normals(loop: PackedVector2Array) -> PackedVector2Array:
	var count := loop.size()
	var normals := PackedVector2Array()

	normals.resize(count)

	for i in count:
		var tangent := (loop[(i + 1) % count] - loop[(i - 1 + count) % count]).normalized()
		normals[i] = Vector2(tangent.y, -tangent.x)

	return normals

static func _bevel_widths(loop: PackedVector2Array, bevel: float) -> PackedFloat32Array:
	var count := loop.size()
	var limits := PackedFloat32Array()

	limits.resize(count)

	for i in count:
		var to_point := loop[i] - loop[(i - 1 + count) % count]
		var from_point := loop[(i + 1) % count] - loop[i]
		var turn := to_point.angle_to(from_point)

		limits[i] = bevel

		if turn < 0.0:
			var radius := (to_point.length() + from_point.length()) * 0.5 / -turn
			limits[i] = minf(bevel, radius * 0.5)

	var widths := PackedFloat32Array()
	widths.resize(count)

	for i in count:
		widths[i] = minf(limits[i], minf(limits[(i - 1 + count) % count], limits[(i + 1) % count]))

	return widths

static func smooth_outlines(outlines: Array, iterations: int, max_offset: float, subdivisions: int) -> Array:
	var smoothed: Array = []
	smoothed.resize(outlines.size())
	var below: Dictionary[Vector2, Vector2] = {}

	for level in range(1, outlines.size()):
		var current: Dictionary[Vector2, Vector2] = {}
		var loops: Array[PackedVector2Array] = []

		for loop: PackedVector2Array in outlines[level]:
			var points := _smooth_loop(loop, iterations, max_offset, below)

			for i in loop.size():
				current[loop[i]] = points[i]
			for i in subdivisions:
				points = _chaikin_step(points)
			loops.append(points)

		smoothed[level] = loops
		below = current

	return smoothed

static func _smooth_loop(loop: PackedVector2Array, iterations: int, max_offset: float, pinned: Dictionary[Vector2, Vector2]) -> PackedVector2Array:
	var pinned_indices := PackedInt32Array()
	for i in loop.size():
		if pinned.has(loop[i]):
			pinned_indices.append(i)

	var points := loop.duplicate()
	_apply_pins(points, loop, pinned_indices, pinned)

	for i in iterations:
		points = _laplacian_step(points, TAUBIN_SHRINK)
		_apply_pins(points, loop, pinned_indices, pinned)

		points = _laplacian_step(points, TAUBIN_INFLATE)
		_apply_pins(points, loop, pinned_indices, pinned)

	for i in points.size():
		points[i] = loop[i] + (points[i] - loop[i]).limit_length(max_offset)

	_apply_pins(points, loop, pinned_indices, pinned)

	return points

static func _apply_pins(points: PackedVector2Array, loop: PackedVector2Array, pinned_indices: PackedInt32Array, pinned: Dictionary[Vector2, Vector2]) -> void:
	for i in pinned_indices:
		points[i] = pinned[loop[i]]

static func _laplacian_step(points: PackedVector2Array, factor: float) -> PackedVector2Array:
	var count := points.size()
	var result := PackedVector2Array()

	result.resize(count)

	for i in count:
		var previous := points[(i - 1 + count) % count]
		var next := points[(i + 1) % count]
		result[i] = points[i] + factor * ((previous + next) * 0.5 - points[i])

	return result

static func _chaikin_step(points: PackedVector2Array) -> PackedVector2Array:
	var count := points.size()
	var result := PackedVector2Array()

	result.resize(count * 2)

	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		result[i * 2] = a.lerp(b, 0.25)
		result[i * 2 + 1] = a.lerp(b, 0.75)

	return result
