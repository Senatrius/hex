@tool
extends Node3D
## The painter's helpers in the viewport: the brush outline, and optionally a
## quick look at the map instead of the real terrain: water with the hex grid
## on it and a plain hex column for every land cell, coloured by level. Lives
## under the MapGenerator in map space and is never saved.

const WATER_SHADER := preload("water_grid.gdshader")
## Column width as a part of a full hex, so the grid shows between columns.
const COLUMN_INSET := 0.9
## The brush outline floats this far above the columns, as a part of hex_size.
const BRUSH_LIFT := 0.03

var _map: MapGenerator
var _grid: HexGrid
var _data: HexMapData
var _level_colors := PackedColorArray()
var _columns: MultiMeshInstance3D
var _brush: MeshInstance3D
var _brush_material: StandardMaterial3D


## `grid` is a plain, unwarped grid of the same data, matching the columns.
## Without `columns`, only the brush outline is shown, over the real terrain.
func setup(map: MapGenerator, grid: HexGrid, columns: bool = true) -> void:
	_map = map
	_grid = grid
	_data = map.map_data
	# Low to high, as the strategy map colours open ground.
	_level_colors.resize(map.level_count + 1)
	for level in _level_colors.size():
		_level_colors[level] = map.board.map_low.lerp(map.board.map_high,
				float(level) / map.level_count)

	_brush_material = StandardMaterial3D.new()
	_brush_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brush_material.no_depth_test = true
	_brush_material.albedo_color = Color.WHITE
	_brush = MeshInstance3D.new()
	_brush.name = "Brush"
	_brush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_brush)
	if not columns:
		return

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.9
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _column_mesh(grid.hex_size * COLUMN_INSET)
	multimesh.instance_count = _data.width * _data.height
	_columns = MultiMeshInstance3D.new()
	_columns.name = "Columns"
	_columns.multimesh = multimesh
	_columns.material_override = material
	add_child(_columns)
	for index in multimesh.instance_count:
		_update_column(index)

	add_child(_water_plane())


## Redraws the columns of these cells (indices into the map data's levels).
func update_cells(indices: PackedInt32Array) -> void:
	if _columns == null:
		return
	for index in indices:
		_update_column(index)


## Outlines the cells the brush would paint. Empty hides it.
func show_brush(hexes: Array[Vector2i]) -> void:
	if hexes.is_empty():
		_brush.mesh = null
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, _brush_material)
	var radius := _grid.hex_size * COLUMN_INSET
	for hex in hexes:
		var centre := _grid.axial_to_world(hex)
		centre.y = _grid.level_to_y(maxi(_grid.get_height(hex), 0)) + BRUSH_LIFT * _grid.hex_size
		for corner in 6:
			mesh.surface_add_vertex(centre + _corner(corner, radius))
			mesh.surface_add_vertex(centre + _corner(corner + 1, radius))
	mesh.surface_end()
	_brush.mesh = mesh


func _update_column(index: int) -> void:
	var column := index % _data.width
	var row := index / _data.width
	var level := mini(_data.levels[index], _map.level_count)
	var hex := HexGrid.offset_to_axial(column, row)
	# Water cells get no column: scaled to nothing.
	var height := _grid.level_to_y(level)
	var basis := Basis.from_scale(Vector3.ONE * (1.0 if level > 0 else 0.0))
	basis.y *= height
	_columns.multimesh.set_instance_transform(index, Transform3D(basis, _grid.axial_to_world(hex)))
	_columns.multimesh.set_instance_color(index, _level_colors[level] if level > 0 else Color.BLACK)


## A hex column of the given corner radius, from y 0 to y 1.
static func _column_mesh(radius: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3.UP
	for corner in 6:
		var a := _corner(corner, radius)
		var b := _corner(corner + 1, radius)
		# Top: a fan around the centre.
		tool.set_normal(Vector3.UP)
		tool.add_vertex(top)
		tool.add_vertex(a + top)
		tool.add_vertex(b + top)
		# Side: a quad facing out.
		var outward := ((a + b) * 0.5).normalized()
		tool.set_normal(outward)
		for vertex: Vector3 in [a, a + top, b + top, a, b + top, b]:
			tool.add_vertex(vertex)
	return tool.commit()


## Corner `i` of a hex of `radius`: corners lie along +-X, as in HexGrid.
static func _corner(i: int, radius: float) -> Vector3:
	var angle := TAU * i / 6.0
	return Vector3(cos(angle), 0.0, sin(angle)) * radius


func _water_plane() -> MeshInstance3D:
	# Covers the map's cells with a margin of a few hexes.
	var bounds := AABB()
	var first := true
	for hex: Vector2i in _grid.heights:
		var centre := _grid.axial_to_world(hex)
		if first:
			bounds = AABB(centre, Vector3.ZERO)
			first = false
		else:
			bounds = bounds.expand(centre)
	bounds = bounds.grow(_grid.hex_size * 4.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(bounds.size.x, bounds.size.z)
	plane.center_offset = bounds.get_center()
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	material.set_shader_parameter(&"hex_size", _grid.hex_size)
	material.set_shader_parameter(&"grid_origin", Vector2(_grid.origin.x, _grid.origin.z))
	plane.material = material
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return water
