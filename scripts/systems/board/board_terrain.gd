class_name BoardTerrain
extends RefCounted

const FALL_COLUMNS := 6
const LIP_STEPS := 5
const LIP := 0.15
const TUCK := 0.01


static func build_chunk(grid: HexGrid, hexes: Array, floor_y: float) -> Array:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for hex: Vector2i in hexes:
		var level := grid.get_height(hex)
		if level <= 0:
			continue
		var is_lake := grid.lakes.has(hex)
		var y := grid.top_y(hex)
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
			var beside := hex + HexGrid.DIRECTIONS[k]
			var lower := maxi(grid.get_height(beside), 0)
			var foot := grid.top_y(beside) if lower > 0 else floor_y
			if foot >= y:
				continue
			if is_lake:
				_add_fall(grid, hex, k, y, foot, vertices, normals, uvs, uv2s)
				continue
			var tall := maxf(level - lower, HexGrid.LAKE_DIP)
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


static func _add_fall(grid: HexGrid, hex: Vector2i, k: int, y: float, foot: float,
		vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array,
		uv2s: PackedVector2Array) -> void:
	var corners := grid.corners_2d(hex)
	var from := _way_out(grid, hex, k, (k + 5) % 6, y)
	var to := _way_out(grid, hex, k, (k + 1) % 6, y)
	var lip := minf(LIP * grid.hex_size, (y - foot) * 0.8)
	var columns: Array[Array] = []
	for i in FALL_COLUMNS + 1:
		var t := float(i) / FALL_COLUMNS
		var at := corners[k].lerp(corners[(k + 1) % 6], t)
		var out := Vector2(from.x, from.y).lerp(Vector2(to.x, to.y), t).normalized()
		var reach := lip * lerpf(from.z, 1.0, smoothstep(0.0, 0.35, t)) * lerpf(to.z, 1.0, smoothstep(1.0, 0.65, t))
		var column: Array = []
		for step in LIP_STEPS + 2:
			var turn := minf(float(step) / LIP_STEPS, 1.0) * PI * 0.5
			var drop := lip * (1.0 - cos(turn)) if step <= LIP_STEPS else y - foot
			var over := at + out * (reach * sin(turn) - (TUCK * grid.hex_size if step == 0 else 0.0))
			column.append([Vector3(over.x, y - drop - (TUCK if step == 0 else 0.0), over.y),
					Vector3(out.x * sin(turn), cos(turn), out.y * sin(turn)),
					Vector2((y - drop - foot) / grid.hex_size,
							(lip * turn if step <= LIP_STEPS else lip * PI * 0.5 + y - foot - lip) / grid.hex_size)])
		columns.append(column)
	for i in FALL_COLUMNS:
		for step in LIP_STEPS + 1:
			for corner: Array in [columns[i][step], columns[i][step + 1], columns[i + 1][step],
					columns[i + 1][step], columns[i][step + 1], columns[i + 1][step + 1]]:
				vertices.append(corner[0])
				normals.append(corner[1])
				uvs.append(corner[2])
				uv2s.append(Vector2((y - foot) / grid.hex_size, 1.0))


static func _way_out(grid: HexGrid, hex: Vector2i, k: int, side: int, y: float) -> Vector3:
	var here := grid.axial_to_world(hex)
	var there := grid.axial_to_world(hex + HexGrid.DIRECTIONS[k])
	var beside := hex + HexGrid.DIRECTIONS[side]
	var third := grid.axial_to_world(beside)
	var top := grid.top_y(beside)
	var way := there - here
	var is_open := 1.0
	if top < y:
		way += third - here
	elif grid.lakes.has(beside) and is_equal_approx(top, y):
		way = there - (here + third) * 0.5
	else:
		is_open = 0.0
	var flat := Vector2(way.x, way.z).normalized()
	return Vector3(flat.x, flat.y, is_open)


static func water_mesh(grid: HexGrid, margin: float) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(grid.origin.x, grid.origin.z) * 2.0 + Vector2.ONE * margin * 2.0 * grid.hex_size
	return plane
