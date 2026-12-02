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
