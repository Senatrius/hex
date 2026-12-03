@tool
extends MultiMeshInstance3D

@export_category("Grid")
@export var grid_width: int = 30
@export var grid_height: int = 45
@export var hex_size: float = 0.5
@export var level_count: int = 20
@export var height_step: float = 1.0
@export var heightmap: Texture2D

@export_category("Smoothing")
@export_range(0, 20) var smoothing_iterations: int = 10
@export_range(0.0, 1.0) var smoothing_max_offset: float = 0.5
@export_range(0, 4) var smoothing_subdivisions: int = 3

@export_category("Look")
@export var wall_color: Color = Color(0.66, 0.671, 0.649, 1.0)

@export_category("Debug")
@export var show_level_outlines: bool = true

@export_tool_button("Regenerate map")
var regen = _generate_terrain

var grid: HexGrid
var outlines: Array = []
var smooth_outlines: Array = []

var _walls: MeshInstance3D
var _outline_debug: MeshInstance3D

func _ready() -> void:
	_generate_terrain()

func _generate_terrain() -> void:
	if multimesh == null or multimesh.mesh == null:
		printerr("Mesh not found")
		return

	if heightmap == null:
		printerr("Missing heightmap")
		return

	grid = HexGrid.from_heightmap(heightmap.get_image(), grid_width, grid_height,
			level_count, hex_size, height_step)

	outlines.clear()
	outlines.resize(level_count + 1)

	for level in range(1, level_count + 1):
		outlines[level] = TerrainGenerator.extract_outlines(grid, level)

	smooth_outlines = TerrainGenerator.smooth_outlines(outlines, smoothing_iterations,
		smoothing_max_offset * hex_size, smoothing_subdivisions)

	_place_hex_caps()
	_build_walls()
	_draw_level_outlines()


func _place_hex_caps() -> void:
	multimesh.instance_count = grid.heights.size()

	var instance_index := 0

	for hex: Vector2i in grid.heights:
		var level := grid.heights[hex]

		if level <= 0:
			continue

		var cap_position := grid.axial_to_world(hex)
		cap_position.y = grid.level_to_y(level)
		multimesh.set_instance_transform(instance_index, Transform3D(Basis(), cap_position))
		instance_index += 1

	multimesh.visible_instance_count = instance_index

func _build_walls() -> void:
	if _walls != null:
		_walls.queue_free()

	var material := StandardMaterial3D.new()
	material.albedo_color = wall_color
	material.roughness = 0.9

	_walls = MeshInstance3D.new()
	_walls.name = "TerrainWalls"
	_walls.mesh = TerrainGenerator.build_walls(grid, smooth_outlines)
	_walls.material_override = material

	add_child(_walls)

func _draw_level_outlines() -> void:
	if _outline_debug != null:
		_outline_debug.queue_free()
		_outline_debug = null

	if not show_level_outlines:
		return

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true

	var points := PackedVector3Array()
	var colors := PackedColorArray()

	for level in range(1, level_count + 1):
		var y := grid.level_to_y(level) + 0.08

		for loop: PackedVector2Array in smooth_outlines[level]:
			var color := Color.CYAN if Geometry2D.is_polygon_clockwise(loop) else Color.YELLOW

			for i in loop.size():
				var a := loop[i]
				var b := loop[(i + 1) % loop.size()]
				points.append(Vector3(a.x, y, a.y))
				points.append(Vector3(b.x, y, b.y))
				colors.append(color)
				colors.append(color)

	if points.is_empty():
		return

	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)

	for i in points.size():
		mesh.surface_set_color(colors[i])
		mesh.surface_add_vertex(points[i])

	mesh.surface_end()

	_outline_debug = MeshInstance3D.new()
	_outline_debug.name = "LevelOutlinesDebug"
	_outline_debug.mesh = mesh
	_outline_debug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	add_child(_outline_debug)
