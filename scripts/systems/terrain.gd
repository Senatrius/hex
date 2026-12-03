extends RefCounted
class_name TerrainGenerator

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


static func _add_wall_loop(surface: SurfaceTool, loop: PackedVector2Array,top: float, bottom: float) -> void:
	var count := loop.size()

	for i in count:
		var a := loop[i]
		var b := loop[(i + 1) % count]
		var direction := (b - a).normalized()
		var normal := Vector3(direction.y, 0.0, -direction.x)
		var top_a := Vector3(a.x, top, a.y)
		var top_b := Vector3(b.x, top, b.y)
		var bottom_a := Vector3(a.x, bottom, a.y)
		var bottom_b := Vector3(b.x, bottom, b.y)

		surface.set_normal(normal)

		for vertex: Vector3 in [top_a, bottom_b, top_b, top_a, bottom_a, bottom_b]:
			surface.add_vertex(vertex)
