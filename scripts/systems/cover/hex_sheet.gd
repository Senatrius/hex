class_name HexSheet
## A mesh of hexes cut into small triangles, lying on the ground, for shaders
## that heap something up on them (see HexCover). UV holds the hex each point
## belongs to, since a point on a border belongs to several.


## The mesh of `hexes` in map space. `cuts` is the number of parts along an edge.
static func build(grid: HexGrid, hexes: Array, cuts: int) -> ArrayMesh:
	var points: Array[Vector2] = []
	var triangles := PackedInt32Array()
	_cut_hex(cuts, points, triangles)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for hex: Vector2i in hexes:
		var first := vertices.size()
		var centre := grid.axial_to_world(hex)
		centre.y = grid.level_to_y(grid.get_height(hex))
		for point in points:
			vertices.append(centre + Vector3(point.x, 0.0, point.y) * grid.hex_size)
			uvs.append(Vector2(hex))
		for index in triangles:
			indices.append(first + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Splits a hex of size 1 into 6 x cuts x cuts triangles.
static func _cut_hex(cuts: int, points: Array[Vector2], triangles: PackedInt32Array) -> void:
	var numbers: Dictionary[Vector2i, int] = {}
	for k in 6:
		var a := Vector2.from_angle(k * PI / 3.0) / cuts
		var b := Vector2.from_angle((k + 1) * PI / 3.0) / cuts
		var spot := func(i: int, j: int) -> int:
			var at := a * i + b * j
			# Neighbouring wedges share the points between them.
			var key := Vector2i((at * 1000.0).round())
			if not numbers.has(key):
				numbers[key] = points.size()
				points.append(at)
			return numbers[key]
		for i in cuts:
			for j in cuts - i:
				triangles.append_array([spot.call(i, j), spot.call(i + 1, j), spot.call(i, j + 1)])
				if i + j < cuts - 1:
					triangles.append_array([spot.call(i + 1, j), spot.call(i + 1, j + 1), spot.call(i, j + 1)])
