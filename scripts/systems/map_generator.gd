@tool
class_name MapGenerator
extends Node3D

@export_category("Grid")
@export var grid_width: int = 160
@export var grid_height: int = 160
@export var hex_size: float = 1.5
@export var level_count: int = 20
@export var height_step: float = 0.3
@export var heightmap: Texture2D

@export_category("Terrain style")
## On: cut the terrain from a smooth height field in thin slices, for organic,
## terraced edges ("Height field" settings). Off: trace the hex outlines
## ("Smoothing" and "Edges" settings).
@export var use_height_field: bool = true

@export_category("Height field")
## Thin slices per height level; more give finer terraces.
@export_range(1, 8) var slices_per_level: int = 1
## Smooth noise that bends hex borders into irregular, lobed shapes. Its
## frequency is per world unit.
@export var warp_noise: FastNoiseLite = _default_warp_noise()
## How far the warp may move a hex border, as a fraction of hex_size.
@export_range(0.0, 0.4) var warp_amount: float = 0.3
## How far a higher hex's slope may spill onto a lower neighbour, as a fraction
## of hex_size.
@export_range(0.0, 0.8) var skirt_width: float = 0.45
## Share of the skirt a one-level step falls across; taller cliffs use more.
@export_range(0.05, 0.95) var step_spread: float = 0.55
## Every hex is flat at its own height within this distance of its centre, as a
## fraction of hex_size, for towers and units; skirts give way around it.
## Capped at 0.866 - warp_amount, so the pad stays inside the hex.
@export_range(0.0, 0.7) var flat_radius: float = 0.4
## 0: even terraces along a cliff. Higher: some stretches steeper than others.
@export_range(0.0, 3.0) var skirt_variation: float = 1.5
## Distance between field samples, as a fraction of hex_size. Smaller traces
## finer detail; the time it takes grows with the square of 1 / spacing.
@export_range(0.05, 0.5) var sample_spacing: float = 0.2
## Drops outline points this close to a straight line through their
## neighbours, as a fraction of hex_size. Smaller gives smoother curves up close
## but more triangles.
@export_range(0.0, 0.1, 0.001) var contour_simplify: float = 0.02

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
@export_range(0, 8) var bevel_segments: int = 3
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
## The outlines the mesh is built from; index n is the slab whose top lies at
## n * _layer_height.
var smooth_outlines: Array = []
var _layer_height := 1.0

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


static func _default_warp_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.4
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.45
	return noise


func _ready() -> void:
	_generate_terrain()

func _generate_terrain() -> void:
	if heightmap == null:
		printerr("Missing heightmap")
		return

	grid = HexGrid.from_heightmap(heightmap.get_image(), grid_width, grid_height,
			level_count, hex_size, height_step)

	if use_height_field:
		_trace_height_field()
	else:
		_trace_hex_outlines()

	_build_terrain()
	_draw_level_outlines()


func _trace_height_field() -> void:
	var settings := TerrainField.Settings.new()
	settings.slices_per_level = slices_per_level
	settings.sample_spacing = sample_spacing * hex_size
	settings.warp_noise = warp_noise
	settings.warp_amount = warp_amount * hex_size
	settings.skirt_width = skirt_width * hex_size
	settings.step_spread = step_spread
	settings.flat_radius = flat_radius * hex_size
	settings.skirt_variation = skirt_variation
	settings.simplify = contour_simplify * hex_size

	var field := TerrainField.new(grid, level_count, settings)
	field.build()
	outlines = field.outlines()
	smooth_outlines = outlines
	_layer_height = height_step / slices_per_level


func _trace_hex_outlines() -> void:
	outlines = TerrainGenerator.extract_all_outlines(grid, level_count)
	smooth_outlines = TerrainGenerator.smooth_outlines(outlines, smoothing_iterations,
		smoothing_max_offset * hex_size, smoothing_subdivisions)
	if edge_noise != null and edge_noise_amplitude > 0.0:
		smooth_outlines = TerrainGenerator.roughen_outlines(smooth_outlines, edge_noise,
				edge_noise_amplitude * hex_size, edge_layer_variation)
	smooth_outlines = TerrainGenerator.simplify_outlines(smooth_outlines,
			smoothing_simplify * hex_size)
	_layer_height = height_step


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
	style.layer_height = _layer_height
	style.base_depth = height_step

	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	# No owner is set, so the generated nodes are never saved into the scene file.
	add_child(_terrain)

	var chunks := TerrainGenerator.split_into_chunks(smooth_outlines, chunk_size, style)
	var chunk_list := chunks.chunks()
	# Build the chunks' geometry on all CPU cores; meshes and nodes are made
	# here on the main thread.
	var chunk_data: Array[TerrainGenerator.MeshData] = []
	chunk_data.resize(chunk_list.size())
	var mutex := Mutex.new()
	var build_one := func(index: int) -> void:
		var data := TerrainGenerator.build_chunk_data(chunks, chunk_list[index], style)
		mutex.lock()
		chunk_data[index] = data
		mutex.unlock()
	var task := WorkerThreadPool.add_group_task(build_one, chunk_list.size(), -1, false,
			"Terrain chunks")
	WorkerThreadPool.wait_for_group_task_completion(task)

	for index in chunk_list.size():
		var chunk := chunk_list[index]
		var mesh := chunk_data[index].to_mesh()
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

	for level in range(1, smooth_outlines.size()):
		var y := (level + 0.3) * _layer_height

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
