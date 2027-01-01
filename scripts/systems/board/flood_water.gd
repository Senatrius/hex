class_name FloodWater
extends Node3D

const CUTS := 4
const PUFFS := 4

var _sheet := MeshInstance3D.new()
var _spray := MultiMeshInstance3D.new()
var _water := ShaderMaterial.new()
var _mist := ShaderMaterial.new()


func _ready() -> void:
	_water.shader = preload("res://assets/shaders/board/flood.gdshader")
	_mist.shader = preload("res://assets/shaders/board/flood_spray.gdshader")
	for part: GeometryInstance3D in [_sheet, _spray]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	_sheet.material_override = _water
	_spray.material_override = _mist
	visible = false


func lay(map: MapGenerator, along: Dictionary[Vector2i, float]) -> void:
	_sheet.mesh = null
	_spray.multimesh = null
	if along.is_empty():
		return
	global_transform = map.global_transform
	for material: ShaderMaterial in [_water, _mist]:
		material.set_shader_parameter(&"noise_tex", map.board.noise_tex)
		material.set_shader_parameter(&"level", map.grid.height_step)
	for color: StringName in [&"mid", &"shallow", &"foam", &"dirt"]:
		_water.set_shader_parameter(color, map.board.get(color))
	_water.set_shader_parameter(&"hex_size", map.grid.hex_size)
	_sheet.mesh = _sheet_of(map.grid, along)
	_spray.multimesh = _puffs_of(map.grid, along)


func show_front(front: float, sunk: float) -> void:
	visible = _sheet.mesh != null and sunk < 1.0 and front > -4.0
	for material: ShaderMaterial in [_water, _mist]:
		material.set_shader_parameter(&"front", front)
		material.set_shader_parameter(&"sunk", sunk)


func _sheet_of(grid: HexGrid, along: Dictionary[Vector2i, float]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hex in along:
		var corners: Array[Vector3] = []
		var marks: Array[Vector2] = []
		var flat := grid.corners_2d(hex)
		for k in 6:
			var sharing: Array[Vector2i] = [hex]
			var open := 1.0
			for way: Vector2i in [HexGrid.DIRECTIONS[k], HexGrid.DIRECTIONS[(k + 5) % 6]]:
				if along.has(hex + way):
					sharing.append(hex + way)
				elif not grid.is_water(hex + way):
					open = 0.0
			var high := 0.0
			var far := 0.0
			for other in sharing:
				high += grid.top_y(other) / sharing.size()
				far += along[other] / sharing.size()
			corners.append(Vector3(flat[k].x, high, flat[k].y))
			marks.append(Vector2(far, open))
		var middle := grid.axial_to_world(hex)
		middle.y = grid.top_y(hex)
		for k in 6:
			var n := (k + 1) % 6
			_add_cut(st, [middle, corners[k], corners[n]], [Vector2(along[hex], 1.0), marks[k], marks[n]])
			if grid.is_water(hex + HexGrid.DIRECTIONS[k]):
				_add_end(st, corners[k], corners[n], marks[k], marks[n], grid.top_y(hex + HexGrid.DIRECTIONS[k]))
	return st.commit()


func _add_cut(st: SurfaceTool, points: Array[Vector3], marks: Array[Vector2]) -> void:
	var put := func(a: int, b: int) -> void:
		var u := float(a) / CUTS
		var v := float(b) / CUTS
		st.set_uv(marks[0] * (1.0 - u - v) + marks[1] * u + marks[2] * v)
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(points[0] * (1.0 - u - v) + points[1] * u + points[2] * v)
	for a in CUTS:
		for b in CUTS - a:
			put.call(a, b)
			put.call(a + 1, b)
			put.call(a, b + 1)
			if a + b < CUTS - 1:
				put.call(a + 1, b)
				put.call(a + 1, b + 1)
				put.call(a, b + 1)


func _add_end(st: SurfaceTool, from: Vector3, to: Vector3, here: Vector2, there: Vector2, foot: float) -> void:
	for corner: Array in [[from, here, 0.0], [from, here, 1.0], [to, there, 0.0],
			[to, there, 0.0], [from, here, 1.0], [to, there, 1.0]]:
		var at: Vector3 = corner[0]
		st.set_uv(corner[1])
		st.set_uv2(Vector2(corner[2], 1.0))
		st.add_vertex(Vector3(at.x, foot if corner[2] > 0.0 else at.y, at.z))


func _puffs_of(grid: HexGrid, along: Dictionary[Vector2i, float]) -> MultiMesh:
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = along.size() * PUFFS
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var i := 0
	for hex in along:
		for n in PUFFS:
			var at := grid.axial_to_world(hex) + Vector3(dice.randf_range(-0.8, 0.8), 0.0, dice.randf_range(-0.8, 0.8)) * grid.hex_size
			at.y = grid.top_y(hex)
			puffs.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			puffs.set_instance_custom_data(i, Color(along[hex], dice.randf(), grid.hex_size * dice.randf_range(0.6, 1.1)))
			i += 1
	return puffs
