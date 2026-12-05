class_name RoadMesh
extends RefCounted
## A placeholder look for the road until path pieces get real art: a flat
## ribbon on top of the terrain, running from cell centre to cell centre. Where
## two cells differ in level, it steps straight up or down halfway between them.
## Cell centres are used because they always lie inside their visible cell, and
## the line between two neighbours' centres never crosses a third cell.


## Pieces each half of a segment is cut into, so the ribbon follows the
## ground's bumps (see HexGrid.surface_offset()).
const STEPS_PER_HALF := 4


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
		var level_a := _level(grid, from)
		var level_b := _level(grid, to)
		var a := _flat(grid, from)
		var b := _flat(grid, to)
		var middle := (a + b) * 0.5
		var side := Vector2(b.y - a.y, a.x - b.x).normalized() * half
		# Each half follows the ground of its own hex.
		for i in STEPS_PER_HALF:
			var p0 := a.lerp(middle, float(i) / STEPS_PER_HALF)
			var p1 := a.lerp(middle, float(i + 1) / STEPS_PER_HALF)
			_add_strip(vertices, indices, grid, p0, p1, side, level_a, level_a, lift)
		if level_a != level_b:
			# A riser straight up or down where the levels meet.
			_add_quad(vertices, indices,
					_on_ground(grid, middle - side, level_a, lift),
					_on_ground(grid, middle + side, level_a, lift),
					_on_ground(grid, middle + side, level_b, lift),
					_on_ground(grid, middle - side, level_b, lift))
		for i in STEPS_PER_HALF:
			var p0 := middle.lerp(b, float(i) / STEPS_PER_HALF)
			var p1 := middle.lerp(b, float(i + 1) / STEPS_PER_HALF)
			_add_strip(vertices, indices, grid, p0, p1, side, level_b, level_b, lift)
		joints[from] = true
		joints[to] = true

	# A hexagon at every centre fills the gaps where segments meet at an angle.
	for hex: Vector2i in joints:
		var center := _flat(grid, hex)
		var level := _level(grid, hex)
		var first := vertices.size()
		vertices.append(_on_ground(grid, center, level, lift))
		for corner in 6:
			var angle := corner * PI / 3.0
			vertices.append(_on_ground(grid, center + Vector2(cos(angle), sin(angle)) * half,
					level, lift))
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


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var center := grid.axial_to_world(hex)
	return Vector2(center.x, center.z)


static func _level(grid: HexGrid, hex: Vector2i) -> int:
	return maxi(grid.get_height(hex), 0)


## A point on the ground of a hex of `level` at map-space X/Z `point`, `lift`
## above it.
static func _on_ground(grid: HexGrid, point: Vector2, level: int, lift: float) -> Vector3:
	return Vector3(point.x, grid.surface_y(point, level) + lift, point.y)


## The ribbon from p0 to p1, `side` wide each way, on the ground.
static func _add_strip(vertices: PackedVector3Array, indices: PackedInt32Array, grid: HexGrid,
		p0: Vector2, p1: Vector2, side: Vector2, level0: int, level1: int, lift: float) -> void:
	_add_quad(vertices, indices,
			_on_ground(grid, p0 - side, level0, lift),
			_on_ground(grid, p0 + side, level0, lift),
			_on_ground(grid, p1 + side, level1, lift),
			_on_ground(grid, p1 - side, level1, lift))


## Two triangles. The road material draws both sides, so winding does not matter.
static func _add_quad(vertices: PackedVector3Array, indices: PackedInt32Array,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var first := vertices.size()
	vertices.append_array([a, b, c, d])
	indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
