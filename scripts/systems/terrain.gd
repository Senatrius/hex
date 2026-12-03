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

static func build_walls(grid: HexGrid, outlines: Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_geometry := false

	for level in range(1, outlines.size()):
		var top := grid.level_to_y(level)
		var bottom := grid.level_to_y(level - 1) if level > 1 else -grid.height_step

		for loop: PackedVector2Array in outlines[level]:
			_add_wall_loop(surface, loop, top, bottom)
			has_geometry = true

	if not has_geometry:
		return ArrayMesh.new()
	surface.index()
	return surface.commit()


static func _add_wall_loop(surface: SurfaceTool, loop: PackedVector2Array, top: float, bottom: float) -> void:
	var count := loop.size()
	var normals := PackedVector3Array()

	normals.resize(count)

	for i in count:
		var tangent := (loop[(i + 1) % count] - loop[(i - 1 + count) % count]).normalized()
		normals[i] = Vector3(tangent.y, 0.0, -tangent.x)

	for i in count:
		var j := (i + 1) % count
		var a := loop[i]
		var b := loop[j]
		var top_a := Vector3(a.x, top, a.y)
		var top_b := Vector3(b.x, top, b.y)
		var bottom_a := Vector3(a.x, bottom, a.y)
		var bottom_b := Vector3(b.x, bottom, b.y)

		_add_wall_vertex(surface, top_a, normals[i])
		_add_wall_vertex(surface, bottom_b, normals[j])
		_add_wall_vertex(surface, top_b, normals[j])
		_add_wall_vertex(surface, top_a, normals[i])
		_add_wall_vertex(surface, bottom_a, normals[i])
		_add_wall_vertex(surface, bottom_b, normals[j])


static func _add_wall_vertex(surface: SurfaceTool, vertex: Vector3, normal: Vector3) -> void:
	surface.set_normal(normal)
	surface.add_vertex(vertex)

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
