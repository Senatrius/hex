class_name BoardTerrain
extends RefCounted

static func build_chunk(grid: HexGrid, hexes: Array, floor_y: float) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for hex: Vector2i in hexes:
		var level := grid.get_height(hex)
		if level <= 0:
			continue
		var y := grid.level_to_y(level)
		var centre := grid.axial_to_world(hex) + Vector3.UP * y
		var corners := grid.corners_2d(hex)
		for k in 6:
			var a := Vector3(corners[k].x, y, corners[k].y)
			var b := Vector3(corners[(k + 1) % 6].x, y, corners[(k + 1) % 6].y)
			for point: Vector3 in [centre, a, b]:
				vertices.append(point)
				normals.append(Vector3.UP)
				uvs.append(Vector2.ZERO)
				uv2s.append(Vector2.ZERO)
			var lower := maxi(grid.get_height(hex + HexGrid.DIRECTIONS[k]), 0)
			if lower >= level:
				continue
			var foot := grid.level_to_y(lower) if lower > 0 else floor_y
			var tall := level - lower
			var down := (y - foot) / grid.height_step
			var drop := Vector3.DOWN * (y - foot)
			var out := Vector3((a + b).x * 0.5 - centre.x, 0.0, (a + b).z * 0.5 - centre.z).normalized()
			for corner: Array in [[a, 0.0], [a + drop, down], [b, 0.0], [b, 0.0], [a + drop, down], [b + drop, down]]:
				vertices.append(corner[0])
				normals.append(out)
				uvs.append(Vector2(0.0, corner[1]))
				uv2s.append(Vector2(tall, 0.0))
	if vertices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	return arrays


static func water_mesh(grid: HexGrid, margin: float) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(grid.origin.x, grid.origin.z) * 2.0 + Vector2.ONE * margin * 2.0 * grid.hex_size
	return plane
