@tool
extends Node3D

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
@export_range(0, 4) var smoothing_subdivisions: int = 2
## Drops outline points that are this close to a straight line through their
## neighbours, as a fraction of hex_size. 0 keeps every point.
@export_range(0.0, 0.1, 0.001) var smoothing_simplify: float = 0.01

@export_category("Edges")
## Noise that roughens outline edges into a jagged, cut-paper look. Leave it
## empty for clean curves. Its frequency is per world unit.
@export var edge_noise: FastNoiseLite = _default_edge_noise()
## How far the noise can push an edge in or out, as a fraction of hex_size.
@export_range(0.0, 0.5) var edge_noise_amplitude: float = 0.3
## 0: the layers of a cliff stay stacked exactly. 1: every layer gets its own edge.
@export_range(0.0, 1.0) var edge_layer_variation: float = 0.5

@export_category("Look")
@export var top_color: Color = Color(0.55, 0.68, 0.38)
@export var wall_color: Color = Color(0.66, 0.671, 0.649, 1.0)
@export_range(0.0, 0.5) var bevel_size: float = 0.08
@export_range(1, 8) var bevel_segments: int = 3
## Darkens walls towards their foot, like ambient occlusion.
@export_range(0.0, 1.0) var wall_shade: float = 0.4

@export_category("Chunks")
## Side length of a terrain chunk in world units. Every chunk is its own mesh,
## so chunks outside the camera view are not drawn.
@export_range(4.0, 128.0) var chunk_size: float = 32.0

@export_category("Debug")
@export var show_level_outlines: bool = false

@export_tool_button("Regenerate map")
var regen = _generate_terrain

var grid: HexGrid
var outlines: Array = []
var smooth_outlines: Array = []

var _terrain: Node3D
var _outline_debug: MeshInstance3D

static func _default_edge_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.2
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.5
	noise.fractal_gain = 0.6
	return noise


func _ready() -> void:
	_generate_terrain()

func _generate_terrain() -> void:
	if heightmap == null:
		printerr("Missing heightmap")
		return

	grid = HexGrid.from_heightmap(heightmap.get_image(), grid_width, grid_height,
			level_count, hex_size, height_step)

	outlines = TerrainGenerator.extract_all_outlines(grid, level_count)
	smooth_outlines = TerrainGenerator.smooth_outlines(outlines, smoothing_iterations,
		smoothing_max_offset * hex_size, smoothing_subdivisions)
	if edge_noise != null and edge_noise_amplitude > 0.0:
		smooth_outlines = TerrainGenerator.roughen_outlines(smooth_outlines, edge_noise,
				edge_noise_amplitude * hex_size, edge_layer_variation)
	smooth_outlines = TerrainGenerator.simplify_outlines(smooth_outlines,
			smoothing_simplify * hex_size)

	_build_terrain()
	_draw_level_outlines()


func _build_terrain() -> void:
	if _terrain != null:
		_terrain.queue_free()

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.9

	var style := TerrainGenerator.Style.new()
	style.bevel_size = bevel_size
	style.bevel_segments = bevel_segments
	style.top_color = top_color
	style.wall_color = wall_color
	style.wall_shade = wall_shade

	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	# No owner is set, so the generated nodes are never saved into the scene file.
	add_child(_terrain)

	var chunks := TerrainGenerator.split_into_chunks(grid, smooth_outlines, chunk_size, style)
	for chunk in chunks.chunks():
		var mesh := TerrainGenerator.build_chunk(grid, chunks, chunk, style)
		if mesh.get_surface_count() == 0:
			continue  # Open sea.
		var instance := MeshInstance3D.new()
		instance.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
		instance.mesh = mesh
		instance.material_override = material
		_terrain.add_child(instance)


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
