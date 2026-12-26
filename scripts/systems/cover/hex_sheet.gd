class_name HexSheet
## A mesh of hexes cut into small triangles, lying on the ground, for shaders
## that heap something up on them (see HexCover). UV holds the hex each point
## belongs to, since a point on a border belongs to several.


## Hexes along a side of the pieces a big sheet is split into.
const CHUNK := 10


## Lays a sheet of `hexes` drawn with `material` under `parent`, split into
## chunks, each with a fine mesh for up close and a coarse one beyond `far_from`
## hexes. `rises` is how high the shader may lift it. Returns its parts.
static func lay(parent: Node3D, grid: HexGrid, hexes: Array, material: Material, rises: float,
		near_cuts: int, far_cuts: int, far_from: float, crowding := 1.0) -> Array[MeshInstance3D]:
	var chunks: Dictionary[Vector2i, Array] = {}
	for hex: Vector2i in hexes:
		chunks.get_or_add(HexGrid.axial_to_offset(hex) / CHUNK, []).append(hex)
	var far := far_from * HexGrid.SQRT3 * grid.hex_size
	var parts: Array[MeshInstance3D] = []
	for chunk in chunks:
		for is_far: bool in [false, true]:
			var part := MeshInstance3D.new()
			part.mesh = build(grid, chunks[chunk], far_cuts if is_far else near_cuts, crowding)
			part.material_override = material
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.extra_cull_margin = rises
			if is_far:
				part.visibility_range_begin = far
			else:
				part.visibility_range_end = far
			parent.add_child(part)
			parts.append(part)
	return parts


## The mesh of `hexes` in map space. `cuts` is the number of parts along an
## edge; `crowding` above 1 moves them towards the hex's border, for shaders
## that bend most there.
static func build(grid: HexGrid, hexes: Array, cuts: int, crowding := 1.0) -> ArrayMesh:
	var points: Array[Vector2] = []
	var triangles := PackedInt32Array()
	_cut_hex(cuts, crowding, points, triangles)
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
static func _cut_hex(cuts: int, crowding: float, points: Array[Vector2], triangles: PackedInt32Array) -> void:
	var numbers: Dictionary[Vector2i, int] = {}
	for k in 6:
		var a := Vector2.from_angle(k * PI / 3.0) / cuts
		var b := Vector2.from_angle((k + 1) * PI / 3.0) / cuts
		var spot := func(i: int, j: int) -> int:
			var at := a * i + b * j
			if i + j > 0:
				var out := float(i + j) / cuts
				at *= (1.0 - pow(1.0 - out, crowding)) / out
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
