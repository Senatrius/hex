class_name RoadMesh
extends RefCounted
## A placeholder look for the road until path pieces get real art: a flat
## ribbon on top of the terrain, running from cell centre to cell centre. Where
## two cells differ in level, it steps straight up or down halfway between them.
## Cell centres are used because they always lie inside their visible cell, and
## the line between two neighbours' centres never crosses a third cell.


## Builds a ribbon for road segments, each an Array [from_hex, to_hex], in map
## space. `width` and `lift` (height above the terrain) are in world units.
static func build(grid: HexGrid, segments: Array, width: float, lift: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var joints: Dictionary[Vector2i, bool] = {}
	var half := width * 0.5

	for segment: Array in segments:
		var from: Vector2i = segment[0]
		var to: Vector2i = segment[1]
		var a := _center(grid, from, lift)
		var b := _center(grid, to, lift)
		var middle := (a + b) * 0.5
		var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * half
		var middle_low := Vector3(middle.x, a.y, middle.z)
		var middle_high := Vector3(middle.x, b.y, middle.z)
		_add_quad(vertices, indices, a - side, a + side, middle_low + side, middle_low - side)
		if not is_equal_approx(a.y, b.y):
			_add_quad(vertices, indices, middle_low - side, middle_low + side,
					middle_high + side, middle_high - side)
		_add_quad(vertices, indices, middle_high - side, middle_high + side, b + side, b - side)
		joints[from] = true
		joints[to] = true

	# A hexagon at every centre fills the gaps where segments meet at an angle.
	for hex: Vector2i in joints:
		var center := _center(grid, hex, lift)
		var first := vertices.size()
		vertices.append(center)
		for corner in 6:
			var angle := corner * PI / 3.0
			vertices.append(center + Vector3(cos(angle), 0.0, sin(angle)) * half)
		for corner in 6:
			indices.append_array([first, first + 1 + corner, first + 1 + (corner + 1) % 6])

	var mesh := ArrayMesh.new()
	if indices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _center(grid: HexGrid, hex: Vector2i, lift: float) -> Vector3:
	var center := grid.axial_to_world(hex)
	center.y = grid.level_to_y(grid.get_height(hex)) + lift
	return center


## Two triangles. The road material draws both sides, so winding does not matter.
static func _add_quad(vertices: PackedVector3Array, indices: PackedInt32Array,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var first := vertices.size()
	vertices.append_array([a, b, c, d])
	indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
