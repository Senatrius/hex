@tool
class_name MapGenerator
extends Node3D

@export_category("Grid")
## The painted map (see the Hex Map Painter plugin). When set, it decides the
## map's size and every cell's level; heightmap, grid_width and grid_height
## are only used to import a new one.
@export var map_data: HexMapData
@export var hex_size: float = 0.5
@export var level_count: int = 20
@export var height_step: float = 1.0
@export_group("Heightmap")
## Used when there is no map_data, and by "Import heightmap".
@export var heightmap: Texture2D
@export var grid_width: int = 30
@export var grid_height: int = 45
## Samples the heightmap into a new map data file in res://resources/maps/
## and assigns it, ready for painting.
@export_tool_button("Import heightmap into map data")
var import_heightmap = _import_heightmap
@export_group("")

@export_category("Height field")
## Smooth noise that bends hex borders into irregular, lobed shapes. Its
## frequency is per world unit.
@export var warp_noise: FastNoiseLite = _default_warp_noise()
## How far the warp may move a hex border, as a fraction of hex_size.
@export_range(0.0, 0.4) var warp_amount: float = 0.3
## Distance between field samples, as a fraction of hex_size. Smaller traces
## finer detail; the time it takes grows with the square of 1 / spacing.
@export_range(0.05, 0.5) var sample_spacing: float = 0.2
## Drops outline points this close to a straight line through their
## neighbours, as a fraction of hex_size. Smaller gives smoother curves up close
## but more triangles.
@export_range(0.0, 0.1, 0.001) var contour_simplify: float = 0.02

@export_category("Look")
## Colors levels from the bottom of the gradient (level 1) to its top (the
## highest level), evenly spaced. Set the gradient's interpolation to Constant
## for hard bands. Empty: every level uses top_color and wall_color.
@export var layer_colors: Gradient
## With layer_colors: how much darker walls are than their level's top.
## 0 gives every layer one single color.
@export_range(0.0, 1.0) var layer_wall_darkening: float = 0.0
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
var regen = regenerate

var grid: HexGrid
## Outlines of every level (index = level, 0 unused), from TerrainField.outlines().
var outlines: Array = []

var _terrain: Node3D
var _outline_debug: MeshInstance3D

static func _default_warp_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.4
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.45
	return noise


func _ready() -> void:
	regenerate()


## Builds the grid and the terrain from map_data (or the heightmap).
func regenerate() -> void:
	if map_data != null:
		grid = HexGrid.from_data(map_data, level_count, hex_size, height_step)
	elif heightmap != null:
		grid = HexGrid.from_heightmap(heightmap.get_image(), grid_width, grid_height,
				level_count, hex_size, height_step)
	else:
		printerr("MapGenerator: set map_data or a heightmap.")
		return
	# The terrain bends hex borders with this warp; the grid knows it too, so
	# picking and outlines match the cells the player sees.
	grid.warp = CellWarp.new(warp_noise, warp_amount * hex_size)

	_trace_height_field()
	_build_terrain()
	_draw_level_outlines()


## Shows or hides the generated terrain, for the painter's preview.
func set_terrain_visible(shown: bool) -> void:
	if _terrain != null:
		_terrain.visible = shown
	if _outline_debug != null:
		_outline_debug.visible = shown


func _import_heightmap() -> void:
	if heightmap == null:
		printerr("MapGenerator: set a heightmap to import.")
		return
	var data := HexMapData.from_image(heightmap.get_image(), grid_width, grid_height, level_count)
	var folder := "res://resources/maps"
	DirAccess.make_dir_recursive_absolute(folder)
	# A new file every time, so an import never overwrites painted work.
	var base := heightmap.resource_path.get_file().get_basename()
	var path := "%s/%s.tres" % [folder, base]
	var copy := 2
	while ResourceLoader.exists(path):
		path = "%s/%s_%d.tres" % [folder, base, copy]
		copy += 1
	var error := ResourceSaver.save(data, path)
	if error != OK:
		printerr("MapGenerator: could not save %s (%s)." % [path, error_string(error)])
		return
	map_data = load(path)
	# Changing a property from a script does not mark the scene as changed.
	if Engine.is_editor_hint():
		Engine.get_singleton(&"EditorInterface").mark_scene_as_unsaved()
	print("MapGenerator: imported the heightmap into %s." % path)
	regenerate()


func _trace_height_field() -> void:
	var settings := TerrainField.Settings.new()
	settings.sample_spacing = sample_spacing * hex_size
	settings.warp = grid.warp
	settings.simplify = contour_simplify * hex_size

	var field := TerrainField.new(grid, settings)
	field.build()
	outlines = field.outlines()
	grid.surface = field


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
	style.level_colors = level_colors()
	style.level_wall_darkening = layer_wall_darkening
	style.layer_height = height_step
	style.base_depth = height_step

	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	# No owner is set, so the generated nodes are never saved into the scene file.
	add_child(_terrain)

	var chunks := TerrainGenerator.split_into_chunks(outlines, chunk_size, style)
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


## One color per level from layer_colors (index = level, 0 unused), or none
## without a gradient.
func level_colors() -> PackedColorArray:
	var colors := PackedColorArray()
	if layer_colors == null:
		return colors
	colors.resize(level_count + 1)
	for level in range(1, level_count + 1):
		var offset := 0.0
		if level_count > 1:
			offset = float(level - 1) / (level_count - 1)
		colors[level] = layer_colors.sample(offset)
	return colors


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

	for level in range(1, outlines.size()):
		var y := grid.level_to_y(level) + 0.08  # Just above the top.

		for loop: PackedVector2Array in outlines[level]:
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
