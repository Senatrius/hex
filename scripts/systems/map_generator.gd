@tool
class_name MapGenerator
extends Node3D
## Builds the map from its map data: the hex grid gameplay uses, and the
## terrain mesh (see HexTerrain) in chunks, plus the features painted on hexes.
## When hexes change, update_cells() rebuilds only the chunks around them.

## The settlements and treasures changed (see `sites`).
signal sites_changed
## The painted regions were found again (see map_regions).
signal regions_changed

const TERRAIN_SHADER := preload("res://assets/shaders/hex_terrain.gdshader")
## The board: how far from its hex's centre a road runs level before it ramps
## up to a higher neighbour, as a share of the way to the edge.
const BOARD_CORE := 0.7
## How far the sea reaches beyond the map, in hexes.
const SEA_MARGIN := 200.0
## How far from a settlement its fields can be, in hexes.
const FIELD_REACH := 3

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

@export_category("Board")
## The board look: flat hexes with painted textures (see BoardStyle). While
## set, it replaces the terrain styles, colours and water settings below;
## cliff_levels, water_height and sea_depth still count.
@export var board: BoardStyle = preload("res://resources/board/default.tres")
## Scenery on land with no region or feature painted on it (lone trees).
@export var open_ground: HexFeature
## The fields round settlements (HexFeature.fields): their ground and hedges.
## Only for looks: roads and towers can go on them.
@export var farmland: HexFeature
@export_category("Shape")
## How far hex corners wobble, as a part of hex_size, so hexes are a little
## irregular. 0 gives perfect hexagons.
@export_range(0.0, 0.25, 0.005) var corner_wobble: float = 0.08
## The noise corners wobble by. Its frequency is per world unit.
@export var wobble_noise: FastNoiseLite = _default_wobble_noise()
## Width of the ledge between two hexes two levels apart, as a part of
## hex_size. Half of it lies on each hex.
@export_range(0.0, 0.6, 0.01) var ledge_width: float = 0.3
## Height differences of this many levels or more are one cliff wall; smaller
## ones are steps.
@export_range(2, 10) var cliff_levels: int = 3
## How far the ground bumps up and down, as a part of hex_size, so flat
## ground isn't perfectly flat. Every vertex moves by the same noise at its
## spot, so nothing cracks; towers, the road and features follow it. 0 turns
## bumps off. Terraced style only: the flat style ignores it.
@export_range(0.0, 0.5, 0.005) var ground_bumps: float = 0.05
## The noise the ground bumps by. Sampled in hex sizes, so its frequency is
## per hex: about 0.3 gives a rise or dip every few hexes.
@export var bump_noise: FastNoiseLite = _default_bump_noise()

@export_group("Terraced style")
## Catlike Coding style: flat cores with terraced slopes between them, instead
## of flat hexes with steps and walls. The settings below are for this style.
@export var terraced: bool = false
## Share of the hex its flat core covers; the rest is slopes between hexes.
@export_range(0.4, 0.95, 0.01) var core_size: float = 0.8
## Flat steps per level on a slope. 0 gives smooth ramps.
@export_range(0, 6) var terraces_per_level: int = 2
## Pieces every hex edge is split into, so edges can wobble.
@export_range(1, 8) var edge_segments: int = 3
## How far edge points are pushed sideways, as a part of hex_size.
@export_range(0.0, 0.2, 0.005) var edge_wobble: float = 0.06
## Rings each flat core is cut into, so ground bumps have points to move.
## More gives smoother bumps and more triangles.
@export_range(1, 6) var surface_rings: int = 2
@export_group("")

@export_group("Smooth style")
## Dorfromantik style: the hexes' outlines are rounded into soft shores,
## narrow rivers and rounded slopes; cliffs (cliff_levels or more apart) keep
## steep faces along the hex edges. Gameplay still goes by the painted hexes.
## Replaces the terraced and flat styles while on; uses ground_bumps and
## terraces_per_level from the terraced settings.
@export var smooth_shapes: bool = false
## Rounds every level's outline, not only the shore and rivers, so slopes
## between levels look like the shore.
@export var smooth_land: bool = true
## How round outlines get (outer corners rounded, inner ones filled), as a
## part of hex_size. Rounding, half the widest slope and the wobble together
## stay under 0.75 hex sizes.
@export_range(0.0, 0.5, 0.01) var rounding: float = 0.3
## Width of the slope between levels a slope apart, as a part of hex_size.
@export_range(0.05, 0.9, 0.01) var slope_width: float = 0.6
## Width of the beach from the sea floor up to level 1, as a part of hex_size.
@export_range(0.05, 0.9, 0.01) var shore_width: float = 0.7
## Width of a cliff face, as a part of hex_size.
@export_range(0.05, 1.0, 0.01) var cliff_width: float = 0.25
## Width of a river one hex wide, as a part of hex_size (a hex is about 1.7
## across). Wider water fills its hexes.
@export_range(0.1, 1.7, 0.01) var river_width: float = 0.6
## Noise on the rounded outlines (not cliffs), as a part of hex_size.
@export_range(0.0, 0.3, 0.005) var shape_wobble: float = 0.08
## Lattice steps along each hex edge: smoother curves, more triangles.
@export_range(2, 12) var smooth_detail: int = 6
@export_group("")

@export_category("Look")
## Colours levels from the bottom of the gradient (level 1) to its top (the
## highest level), evenly spaced. Set the gradient's interpolation to Constant
## for hard bands. Empty: every level uses top_color.
@export var layer_colors: Gradient
## How much darker step walls are than their level's colour.
@export_range(0.0, 1.0) var layer_wall_darkening: float = 0.3
@export var top_color: Color = Color(0.55, 0.68, 0.38)
## Mixed into step walls' colour, half and half.
@export var wall_color: Color = Color(0.66, 0.671, 0.649, 1.0)
@export var cliff_color: Color = Color(0.45, 0.43, 0.4)
## Rounded edge where terrain drops, in world units. 0 gives sharp edges.
@export_range(0.0, 2.0, 0.01) var bevel_size: float = 0.08
@export_range(1, 8) var bevel_segments: int = 2
## Darkens walls towards their foot, like ambient occlusion.
@export_range(0.0, 1.0) var wall_shade: float = 0.4
@export_group("Textures")
## Each texture is multiplied by the colours above, so they act as a tint.
## Empty textures leave the plain colours.
@export var ground_texture: Texture2D
@export var wall_texture: Texture2D
@export var cliff_texture: Texture2D
## World units one texture repeat covers.
@export var texture_size: float = 4.0
## 0: plain colours, 1: full texture.
@export_range(0.0, 1.0) var texture_strength: float = 1.0
@export_group("")

@export_group("Cliff readability")
## A light band on the ground along the top of every cliff.
@export var cliff_rim_color: Color = Color(0.95, 0.92, 0.8)
## How much of the outer ring of a cliff-top hex the rim covers. 0 turns it
## off. Wider with fewer surface rings.
@export_range(0.0, 1.0, 0.01) var cliff_rim_width: float = 0.25
@export_range(0.0, 1.0, 0.01) var cliff_rim_strength: float = 0.6
## Rock bands on cliff faces, per level of height. 0 turns them off.
@export_range(0.0, 8.0, 0.1) var cliff_strata_per_level: float = 1.0
## How much darker the dark rock bands are.
@export_range(0.0, 1.0, 0.01) var cliff_strata_strength: float = 0.25
## How much darker the foot of a cliff is than its top.
@export_range(0.0, 1.0, 0.01) var cliff_foot_shade: float = 0.45
## A lighter lip along the top of each cliff face, in the rim colour.
@export_range(0.0, 1.0, 0.01) var cliff_lip_strength: float = 0.3
@export_group("")

@export_category("Water")
## A water surface over water hexes (level 0) and their shores.
@export var water: bool = true
## Where the surface is between the sea floor (0) and level 1 (1).
@export_range(0.05, 0.95, 0.01) var water_height: float = 0.6
## How far below level 1 the sea floor is, in levels.
@export_range(0.25, 4.0, 0.05) var sea_depth: float = 1.0
@export var sea_floor_color: Color = Color(0.5, 0.47, 0.36)
## The water's look (a toon_water.gdshader material by default).
@export var water_material: Material = preload("res://resources/water/toon_water.tres")
## Each hex's water is cut into 6 * subdivisions^2 triangles for the waves to
## move. More is smoother and costs more.
@export_range(1, 6) var water_subdivisions: int = 2

@export_category("Features")
## What can be painted on hexes: map data feature 1 is the first of these, and
## so on. Items are placed the same way every time (see HexFeature).
@export var features: Array[HexFeature] = [
	preload("res://resources/features/settlement.tres"),
	preload("res://resources/features/treasure.tres"),
	preload("res://resources/features/capital.tres")
]
## Settlement walls (see HexFeature.Site).
@export var wall_mesh: Mesh
@export var post_mesh: Mesh
## Wall height, as a part of hex_size.
@export_range(0.02, 1.0, 0.01) var site_wall_height: float = 0.18
## Wall thickness, as a part of hex_size.
@export_range(0.01, 0.3, 0.005) var site_wall_thickness: float = 0.05
## Simple wall used from wall_detail_distance (in hexes) on. Same axes as
## wall_mesh, any size: it's fitted.
@export var wall_far_mesh: Mesh
@export_range(0.0, 100.0, 0.5) var wall_detail_distance: float = 8.0

@export_category("Regions")
@export var regions: Array[HexFeature] = [
	preload("res://resources/features/forest.tres"),
	preload("res://resources/features/rocks.tres")
]
## Assets covering the ground in the region
@export var ground_cover: Array[Mesh] = []
## Color tint of the ground in the region
@export var ground_tint: Color

@export_category("Chunks")
## Side length of a terrain chunk in world units. Every chunk is its own mesh,
## so chunks outside the camera view are not drawn, and painting rebuilds only
## the chunks it touches. Fewer, bigger chunks mean fewer draw calls.
@export_range(8.0, 256.0) var chunk_size: float = 64.0

@export_tool_button("Regenerate map")
var regen = regenerate

var grid: HexGrid
## Settlements and treasures painted on the map (see HexFeature.site).
var sites: Array[MapSite] = []
## The site each site hex belongs to, as an index into `sites`.
var site_cells: Dictionary[Vector2i, int] = {}
## Regions: touching hexes painted with the same region, and which one each
## painted hex is in (index into map_regions).
var map_regions: Array[MapRegion] = []
var region_cells: Dictionary[Vector2i, int] = {}

var _terrain: Node3D
var _site_walls: Node3D
var _style: HexTerrain.Style
## The board's cell texture and materials (null without a board).
var _board_cells: BoardCells
var _board_water: MeshInstance3D
var _map_blend := 0.0
## Every scattered item by hex: [MultiMeshes it is in, index in them,
## transform], for clearings.
var _scenery_items: Dictionary[Vector2i, Array] = {}
## The same for settlement walls.
var _wall_items: Dictionary[Vector2i, Array] = {}
## Hexes with fields laid out round settlements, and where landmarks stand.
var _farm_cells: Dictionary[Vector2i, bool] = {}
var _landmark_cells: Dictionary[Vector2i, bool] = {}
## Per layer (roads, towers), hex -> clearings (see set_clearings()).
var _clearings: Dictionary[StringName, Dictionary] = {}
var _material: ShaderMaterial
## Chunk width in hexes, the hexes of each chunk, and each chunk's nodes.
var _chunk_hexes_wide := 8
var _chunk_hexes: Dictionary[Vector2i, Array] = {}
var _chunk_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
var _feature_nodes: Dictionary[Vector2i, Node3D] = {}
var _water_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
## Hexes waiting for update_cells() or update_features().
var _pending_cells: Dictionary[Vector2i, bool] = {}
var _pending_features: Dictionary[Vector2i, bool] = {}
var _update_queued := false


static func _default_bump_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.3
	noise.fractal_octaves = 3
	noise.seed = 7
	return noise


static func _default_wobble_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.25
	return noise


func _ready() -> void:
	regenerate()


## Builds the grid and the whole terrain from map_data (or the heightmap).
func regenerate() -> void:
	if map_data != null:
		grid = HexGrid.from_data(map_data, level_count, hex_size, height_step)
	elif heightmap != null:
		grid = HexGrid.from_heightmap(heightmap.get_image(), grid_width, grid_height,
				level_count, hex_size, height_step)
	else:
		printerr("MapGenerator: set map_data or a heightmap.")
		return
	grid.wobble_noise = wobble_noise
	grid.wobble = corner_wobble * hex_size
	grid.cliff_levels = cliff_levels
	grid.water_y = water_surface_y() if water else -INF
	grid.core_size = core_size if terraced else 1.0
	grid.relief_noise = bump_noise
	grid.relief = ground_bumps * hex_size if terraced or smooth_shapes else 0.0
	grid.shape = _make_shape() if _is_smooth() else null
	if board != null:
		grid.wobble = 0.0
		grid.relief = 0.0
		grid.core_size = BOARD_CORE
		grid.ramps_on_low_side = true
	if _is_smooth():
		# Ladders climb the cliff face, which is cliff_width wide across the
		# edge, out of the distance between the two centres.
		grid.core_size = clampf(1.0 - cliff_width / HexGrid.SQRT3, 0.0, 1.0)
	_build_terrain()


func _is_smooth() -> bool:
	return smooth_shapes and board == null


func _is_terraced() -> bool:
	return terraced and board == null


## Turns the board into the strategy map: 0 is the board, 1 the flat map
## without scenery (see StrategyMap).
func set_map_blend(blend: float) -> void:
	_map_blend = blend
	if board == null:
		return
	_material.set_shader_parameter(&"map_blend", blend)
	if _board_water != null:
		(_board_water.material_override as ShaderMaterial).set_shader_parameter(&"map_blend", blend)
	for material in _scenery_materials():
		material.set_shader_parameter(&"map_blend", blend)
	_show_scenery()


func _show_scenery() -> void:
	for chunk in _feature_nodes:
		_feature_nodes[chunk].visible = _map_blend < 1.0
	if _site_walls != null:
		_site_walls.visible = _map_blend < 0.5


## The materials of the scattered scenery that can sink into the ground.
func _scenery_materials() -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for kind in _scenery_kinds:
		for m in kind.models.size():
			var meshes: Array[Mesh] = [kind.meshes[m]]
			for lod in kind.models[m].lods:
				if lod != null and lod.mesh != null:
					meshes.append(lod.mesh)
			for mesh in meshes:
				for i in mesh.get_surface_count():
					var material := mesh.surface_get_material(i) as ShaderMaterial
					if material != null and not found.has(material) \
							and material.get_shader_parameter(&"mesh_height") != null:
						found.append(material)
	return found


## Shows or hides the generated terrain, for the painter's preview.
func set_terrain_visible(shown: bool) -> void:
	if _terrain != null:
		_terrain.visible = shown


## Rebuilds the terrain around these hexes after their levels changed in
## map_data. Only the chunks they touch are rebuilt, so it is quick enough to
## follow a brush. Several calls in one frame are done together at its end.
func update_cells(hexes: Array[Vector2i]) -> void:
	if grid == null:
		return
	for hex in hexes:
		_pending_cells[hex] = true
	_queue_update()


## Rebuilds scenery in these cells after either the feature or region layer
## changed. Both layers share the same generated chunk nodes.
func update_features(hexes: Array[Vector2i]) -> void:
	_queue_scenery_update(hexes)


## Rebuilds scenery after the painted region layer changed.
func update_regions(hexes: Array[Vector2i]) -> void:
	_queue_scenery_update(hexes)


func _queue_scenery_update(hexes: Array[Vector2i]) -> void:
	if grid == null:
		return
	for hex in hexes:
		_pending_features[hex] = true
	_queue_update()


## One colour per level from layer_colors (index = level, 0 unused), or none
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


func _build_terrain() -> void:
	if _terrain != null:
		_terrain.queue_free()
	_chunk_nodes.clear()
	_feature_nodes.clear()
	_water_nodes.clear()
	_scenery_items.clear()
	_style = _make_style()

	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	# No owner is set, so the generated nodes are never saved into the scene file.
	add_child(_terrain)
	_site_walls = Node3D.new()
	_site_walls.name = "SiteWalls"
	_terrain.add_child(_site_walls)
	_update_sites()
	_update_regions()
	_update_farmland()
	_make_board()

	_chunk_hexes_wide = maxi(roundi(chunk_size / (HexGrid.SQRT3 * hex_size)), 2)
	_chunk_hexes.clear()
	for hex: Vector2i in grid.heights:
		var chunk := _chunk_of(hex)
		if not _chunk_hexes.has(chunk):
			_chunk_hexes[chunk] = []
		_chunk_hexes[chunk].append(hex)
	var chunks: Array[Vector2i] = []
	chunks.assign(_chunk_hexes.keys())
	_build_chunks(chunks)
	_build_features(chunks)


## The terrain's material, and with a board its cell texture and sea.
func _make_board() -> void:
	_board_cells = null
	_board_water = null
	if board == null:
		_material = _make_material()
		return
	_board_cells = BoardCells.new()
	_board_cells.update(grid, ground_at)
	_material = board.terrain_material()
	_material.set_shader_parameter(&"cliff_levels", float(cliff_levels))
	_material.set_shader_parameter(&"level_height", height_step)
	_material.set_shader_parameter(&"map_blend", _map_blend)
	_board_cells.apply(_material, grid)
	if not water:
		return
	var sea := board.water_material()
	sea.set_shader_parameter(&"map_blend", _map_blend)
	_board_cells.apply(sea, grid)
	_board_water = MeshInstance3D.new()
	_board_water.name = "Water"
	_board_water.mesh = BoardTerrain.water_mesh(grid, SEA_MARGIN)
	_board_water.material_override = sea
	_board_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_board_water.position.y = water_surface_y()
	_board_water.layers |= ZoomScale.MAP_LAYER
	_terrain.add_child(_board_water)


## The board's ground on a hex (HexFeature.Ground): its feature's, or else its
## region's.
func ground_at(hex: Vector2i) -> int:
	if map_data == null:
		return HexFeature.Ground.GRASS
	var feature := _feature_id(hex)
	if feature > 0 and feature <= features.size() and features[feature - 1] != null:
		return features[feature - 1].ground
	if _farm_cells.has(hex):
		return farmland.ground
	var region := region_definition_at(hex)
	return region.ground if region != null else HexFeature.Ground.GRASS


func _make_style() -> HexTerrain.Style:
	var style := HexTerrain.Style.new()
	style.level_height = height_step
	# Level 0 is the sea floor.
	style.base_depth = sea_depth * height_step
	style.floor_color = sea_floor_color.srgb_to_linear()
	style.ledge_width = ledge_width * hex_size
	style.bevel = minf(bevel_size, 0.45 * height_step)
	style.bevel_segments = bevel_segments
	style.cliff_levels = cliff_levels
	# The shader takes vertex colours as linear.
	var colors := level_colors()
	for i in colors.size():
		colors[i] = colors[i].srgb_to_linear()
	style.level_colors = colors
	style.top_color = top_color.srgb_to_linear()
	style.wall_color = wall_color.srgb_to_linear()
	style.cliff_color = cliff_color.srgb_to_linear()
	style.wall_darkening = layer_wall_darkening
	style.wall_shade = wall_shade
	style.core_size = core_size
	style.terraces = terraces_per_level
	style.edge_segments = edge_segments
	style.edge_wobble = edge_wobble * hex_size
	style.wobble_noise = wobble_noise
	style.surface_rings = surface_rings
	return style


func _make_shape() -> HexShapeSettings:
	var shape := HexShapeSettings.new()
	shape.smooth_land = smooth_land
	shape.rounding = rounding * hex_size
	shape.slope_width = slope_width * hex_size
	shape.shore_width = shore_width * hex_size
	shape.cliff_width = cliff_width * hex_size
	shape.river_width = river_width * hex_size
	shape.wobble = shape_wobble * hex_size
	var widest := maxf(maxf(slope_width, shore_width), cliff_width) * 0.5
	shape.reach = minf(widest + rounding + shape_wobble + 0.05, 0.75) * hex_size
	shape.wobble_noise = wobble_noise
	shape.detail = smooth_detail
	shape.level_height = height_step
	shape.base_depth = sea_depth * height_step
	shape.terraces = terraces_per_level
	return shape


## Whether the smooth terrain at a point is still the flat top of its level,
## not the slope or shore beside it.
func _is_flat_at(point: Vector2, level: int, area: HexShape.Area) -> bool:
	return absf(HexShape.ground_y(grid, point, area) - HexShape.height_of(grid.shape, level)) \
			< 0.04 * height_step


## The part of a hex that is flat whatever its neighbours are, for items.
func _top_polygon(hex: Vector2i) -> PackedVector2Array:
	if board != null or smooth_shapes:
		# Items check the ground under them instead (see _is_flat_at(); the board is flat).
		return grid.corners_2d(hex)
	if terraced:
		return HexTerraces.top_polygon(grid, hex, _style)
	return HexTerrain.top_polygon(grid, hex, _style)


func _make_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	material.set_shader_parameter(&"ground_texture", ground_texture)
	material.set_shader_parameter(&"wall_texture", wall_texture)
	material.set_shader_parameter(&"cliff_texture", cliff_texture)
	material.set_shader_parameter(&"texture_scale", 1.0 / maxf(texture_size, 0.01))
	material.set_shader_parameter(&"texture_strength", texture_strength)
	material.set_shader_parameter(&"rim_color", cliff_rim_color)
	material.set_shader_parameter(&"rim_width", cliff_rim_width)
	material.set_shader_parameter(&"rim_strength", cliff_rim_strength)
	material.set_shader_parameter(&"strata_frequency", cliff_strata_per_level / maxf(height_step, 0.001))
	material.set_shader_parameter(&"strata_strength", cliff_strata_strength)
	material.set_shader_parameter(&"foot_shade", cliff_foot_shade)
	material.set_shader_parameter(&"lip_strength", cliff_lip_strength)
	return material


## The chunk a hex belongs to, by its column and row.
func _chunk_of(hex: Vector2i) -> Vector2i:
	var offset := HexGrid.axial_to_offset(hex)
	return Vector2i(floori(float(offset.x) / _chunk_hexes_wide),
			floori(float(offset.y) / _chunk_hexes_wide))


## Builds (or rebuilds) these chunks' meshes on all CPU cores; meshes and nodes
## are made here on the main thread.
func _build_chunks(chunks: Array[Vector2i]) -> void:
	var results: Array = []
	results.resize(chunks.size())
	var mutex := Mutex.new()
	var built_grid := grid
	var style := _style
	var hexes_of := _chunk_hexes
	var use_board := board != null
	var use_terraces := terraced and not smooth_shapes
	var use_smooth := smooth_shapes
	var with_water := water and not use_board
	var floor_y := minf(-sea_depth * height_step, 0.0)
	var subdivisions := water_subdivisions
	var water_depth := water_surface_y() + sea_depth * height_step
	var water_meshes: Array = []
	water_meshes.resize(chunks.size())
	var build_one := func(index: int) -> void:
		var hexes: Array = hexes_of.get(chunks[index], [])
		if use_board:
			var arrays := BoardTerrain.build_chunk(built_grid, hexes, floor_y)
			mutex.lock()
			results[index] = arrays
			mutex.unlock()
			return
		var data: HexTerrain.MeshData
		if use_smooth:
			data = HexShape.build_chunk(built_grid, hexes, style)
		elif use_terraces:
			data = HexTerraces.build_chunk(built_grid, hexes, style)
		else:
			data = HexTerrain.build_chunk(built_grid, hexes, style)
		var sheet: ArrayMesh = HexWater.build_chunk(built_grid, hexes, subdivisions, style,
				use_terraces, water_depth) if with_water else null
		mutex.lock()
		results[index] = data
		water_meshes[index] = sheet
		mutex.unlock()
	var task := WorkerThreadPool.add_group_task(build_one, chunks.size(), -1, false,
			"Terrain chunks")
	WorkerThreadPool.wait_for_group_task_completion(task)

	for index in chunks.size():
		var chunk := chunks[index]
		var mesh := ArrayMesh.new()
		if use_board:
			if not results[index].is_empty():
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, results[index])
		else:
			mesh = results[index].to_mesh()
		var instance: MeshInstance3D = _chunk_nodes.get(chunk)
		if mesh.get_surface_count() == 0:
			if instance != null:
				instance.queue_free()
				_chunk_nodes.erase(chunk)
			_set_water(chunk, water_meshes[index])
			continue
		if instance == null:
			instance = MeshInstance3D.new()
			instance.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
			instance.material_override = _material
			instance.layers |= ZoomScale.MAP_LAYER
			_terrain.add_child(instance)
			_chunk_nodes[chunk] = instance
		instance.mesh = mesh
		_set_water(chunk, water_meshes[index])


## Puts a chunk's water sheet in place, or removes it when it has none.
func _set_water(chunk: Vector2i, sheet: ArrayMesh) -> void:
	var instance: MeshInstance3D = _water_nodes.get(chunk)
	if sheet == null or sheet.get_surface_count() == 0:
		if instance != null:
			instance.queue_free()
			_water_nodes.erase(chunk)
		return
	if instance == null:
		instance = MeshInstance3D.new()
		instance.name = "Water_%d_%d" % [chunk.x, chunk.y]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.material_override = water_material
		# The water shader measures depth from its node's height.
		instance.position.y = water_surface_y()
		_terrain.add_child(instance)
		_water_nodes[chunk] = instance
	instance.mesh = sheet


## Height of the water surface in map space.
func water_surface_y() -> float:
	return lerpf(-sea_depth * height_step, height_step, water_height)


func _queue_update() -> void:
	if not _update_queued:
		_update_queued = true
		_apply_pending.call_deferred()


func _apply_pending() -> void:
	_update_queued = false
	if grid == null or _terrain == null:
		_pending_cells.clear()
		_pending_features.clear()
		return
	var terrain_chunks := {}
	var feature_chunks := {}
	for hex: Vector2i in _pending_features:
		feature_chunks[_chunk_of(hex)] = true
		# Region scenery thins out towards a region's edge, so neighbours
		# change too.
		for direction in HexGrid.DIRECTIONS:
			if grid.has_hex(hex + direction):
				feature_chunks[_chunk_of(hex + direction)] = true
	_pending_features.clear()
	for hex: Vector2i in _pending_cells:
		if not grid.has_hex(hex):
			continue
		var offset := HexGrid.axial_to_offset(hex)
		grid.heights[hex] = mini(map_data.get_level(offset.x, offset.y), level_count) \
				if map_data != null else grid.get_height(hex)
		# A hex's pieces depend on its neighbours, and the walls along a
		# neighbour's border on theirs: everything within two steps changes.
		# The smooth style looks one step further (whether water nearby
		# is wide or a river).
		var reach := 1 if board != null else 3 if smooth_shapes else 2
		for dq in range(-reach, reach + 1):
			for dr in range(maxi(-reach, -dq - reach), mini(reach, -dq + reach) + 1):
				var near := hex + Vector2i(dq, dr)
				if grid.has_hex(near):
					terrain_chunks[_chunk_of(near)] = true
	_pending_cells.clear()
	var chunks: Array[Vector2i] = []
	chunks.assign(terrain_chunks.keys())
	if not chunks.is_empty():
		_build_chunks(chunks)
	# Items stand on the terrain, so rebuilt chunks get theirs again too.
	for chunk in chunks:
		feature_chunks[chunk] = true
	if feature_chunks.is_empty():
		return
	_update_sites()
	_update_regions()
	for hex in _update_farmland():
		feature_chunks[_chunk_of(hex)] = true
	var feature_list: Array[Vector2i] = []
	feature_list.assign(feature_chunks.keys())
	_build_features(feature_list)
	if _board_cells != null:
		_board_cells.update(grid, ground_at)


## Finds the settlements and treasures (hexes painted with a site feature that
## touch form one site), redraws the walls and tells listeners.
func _update_sites() -> void:
	sites.clear()
	site_cells.clear()
	if map_data != null:
		for hex: Vector2i in grid.heights:
			if site_cells.has(hex):
				continue

			var feature_id := _feature_id(hex)
			var feature := _site_feature(feature_id)
			if feature == null:
				continue
			var site := MapSite.new()
			site.index = sites.size()
			site.feature = feature
			# Flood fill over touching hexes with the same feature.
			var open: Array[Vector2i] = [hex]
			site_cells[hex] = site.index
			while not open.is_empty():
				var cell: Vector2i = open.pop_back()
				site.cells.append(cell)
				for direction in HexGrid.DIRECTIONS:
					var next := cell + direction
					if not site_cells.has(next) and grid.has_hex(next) \
							and _feature_id(next) == feature_id:
						site_cells[next] = site.index
						open.append(next)
			sites.append(site)
	if _site_walls != null:
		for child in _site_walls.get_children():
			_site_walls.remove_child(child)
			child.free()

		_wall_items.clear()
		var generated_walls := SiteWalls.build(
			grid,
			sites,
			wall_mesh,
			post_mesh,
			site_wall_height * hex_size,
			site_wall_thickness * hex_size,
			# The board's ground is flat, so walls needn't reach below it.
			height_step if board == null else 0.0,
			wall_far_mesh,
			wall_detail_distance * hex_size,
			_wall_items
		)
		_site_walls.add_child(generated_walls)
		for layer: StringName in _clearings:
			for hex: Vector2i in _clearings[layer]:
				_apply_clearings(hex)

	sites_changed.emit()


## Lays out the fields and landmarks of the settlements. Returns the hexes
## whose fields came or went. Fields keep to level, unpainted land, in strips
## of a few hexes; where they go only depends on the land round the site.
func _update_farmland() -> Array[Vector2i]:
	var before := _farm_cells
	_farm_cells = {}
	_landmark_cells = {}
	for site in sites:
		if not site.is_settlement():
			continue
		var middle := Vector3.ZERO
		for cell in site.cells:
			middle += grid.axial_to_world(cell) / site.cells.size()
		var best: Vector2i = site.cells[0]
		for cell in site.cells:
			if grid.axial_to_world(cell).distance_squared_to(middle) \
					< grid.axial_to_world(best).distance_squared_to(middle) - 0.001:
				best = cell
		_landmark_cells[best] = true
		if farmland == null or board == null or site.feature.fields <= 0:
			continue
		var level := grid.get_height(best)
		# Free land within reach, nearest first.
		var near: Array[Vector2i] = []
		var seen: Dictionary[Vector2i, bool] = {}
		var ring: Array[Vector2i] = site.cells.duplicate()
		for cell in ring:
			seen[cell] = true
		for distance in FIELD_REACH:
			var next: Array[Vector2i] = []
			for cell in ring:
				for direction in HexGrid.DIRECTIONS:
					var other := cell + direction
					if seen.has(other):
						continue
					seen[other] = true
					if absi(grid.get_height(other) - level) <= 1 and grid.get_height(other) > 0:
						next.append(other)
						# The nearest ring stays open, so the walls stand free.
						if distance > 0 and _feature_id(other) == 0 and _region_id(other) == 0 \
								and not _farm_cells.has(other):
							near.append(other)
			ring = next
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(site.anchor())
		var left := site.feature.fields
		while left > 0 and not near.is_empty():
			var cell := near[rng.randi() % near.size()]
			for step in rng.randi_range(2, 4):
				if left <= 0 or not near.has(cell):
					break
				near.erase(cell)
				_farm_cells[cell] = true
				left -= 1
				cell += HexGrid.DIRECTIONS[rng.randi() % 6]
	var changed: Array[Vector2i] = []
	for hex in before:
		if not _farm_cells.has(hex):
			changed.append(hex)
	for hex in _farm_cells:
		if not before.has(hex):
			changed.append(hex)
	return changed


## The feature painted on `hex` (0 for none), or 0 under water.
func _feature_id(hex: Vector2i) -> int:
	if grid.get_height(hex) <= 0:
		return 0
	var offset := HexGrid.axial_to_offset(hex)
	return map_data.get_feature(offset.x, offset.y)

func _region_id(hex: Vector2i) -> int:
	if grid.get_height(hex) <= 0:
		return 0
	var offset := HexGrid.axial_to_offset(hex)
	return map_data.get_region(offset.x, offset.y)

## The site feature with this id, or null if it isn't one.
func _site_feature(feature_id: int) -> HexFeature:
	if feature_id <= 0 or feature_id > features.size():
		return null
	var feature := features[feature_id - 1]
	return feature if feature != null and feature.site != HexFeature.Site.NONE else null

## Finds the regions (touching hexes painted with the same region) and tells
## listeners.
func _update_regions() -> void:
	map_regions.clear()
	region_cells.clear()
	if map_data != null:
		for hex: Vector2i in grid.heights:
			if region_cells.has(hex):
				continue
			var id := _region_id(hex)
			if _region_definition(id) == null:
				continue
			var region := MapRegion.new()
			region.index = map_regions.size()
			region.id = id
			region.definition = _region_definition(id)
			var open: Array[Vector2i] = [hex]
			region_cells[hex] = region.index
			while not open.is_empty():
				var cell: Vector2i = open.pop_back()
				region.cells.append(cell)
				for direction in HexGrid.DIRECTIONS:
					var next: Vector2i = cell + direction
					if grid.has_hex(next) and not region_cells.has(next) and _region_id(next) == id:
						region_cells[next] = region.index
						open.append(next)
			map_regions.append(region)
	regions_changed.emit()


## The region painted on `hex` (0 for none, or on water) that shows its
## scenery there: none where a feature (a settlement) owns the hex.
func _scenery_region_id(hex: Vector2i) -> int:
	return 0 if _feature_id(hex) != 0 else _region_id(hex)


## The region painted on `hex` (null for none).
func region_definition_at(hex: Vector2i) -> HexFeature:
	return _region_definition(_region_id(hex))


## Region definition selected by a map cell's region ID (0 means none).
func _region_definition(region_id: int) -> HexFeature:
	if region_id <= 0 or region_id > regions.size():
		return null
	return regions[region_id - 1]

## Places feature and region assets for these chunks. Feature assets take
## priority: a cell with any painted gameplay feature does not spawn region
## assets, but its region ID remains intact for region ground appearance.
## Placement is calculated on worker threads; scene nodes are made here.
func _build_features(chunks: Array[Vector2i]) -> void:
	if map_data == null or chunks.is_empty():
		return
	_scenery_kinds = _find_scenery_kinds()

	var results: Array = []
	results.resize(chunks.size())
	var mutex := Mutex.new()

	var place := func(index: int) -> void:
		var chunk_hexes: Array = _chunk_hexes.get(chunks[index], [])
		var placed_features := _place_features(chunk_hexes)
		var placed_regions := _place_regions(chunk_hexes)

		mutex.lock()
		results[index] = [placed_features, placed_regions]
		mutex.unlock()

	var task := WorkerThreadPool.add_group_task(place, chunks.size(), -1, false,
			"Scenery placement")
	WorkerThreadPool.wait_for_group_task_completion(task)

	for index in chunks.size():
		var chunk := chunks[index]
		var old: Node3D = _feature_nodes.get(chunk)
		if old != null:
			old.queue_free()
			_feature_nodes.erase(chunk)

		for hex: Vector2i in _chunk_hexes.get(chunk, []):
			_scenery_items.erase(hex)
		var placed_features: Array = results[index][0]
		var placed_regions: Array = results[index][1]
		var holder: Node3D = null

		holder = _append_asset_multimeshes(
				holder, features, placed_features, "Feature"
		)
		holder = _append_scenery(holder, placed_regions)

		if holder != null:
			holder.name = "Scenery_%d_%d" % [chunk.x, chunk.y]
			_terrain.add_child(holder)
			_feature_nodes[chunk] = holder
			holder.visible = _map_blend < 1.0
		for layer: StringName in _clearings:
			for hex: Vector2i in _clearings[layer]:
				if _chunk_of(hex) == chunk:
					_apply_clearings(hex)


## Appends one MultiMeshInstance3D per populated asset definition.
## `placements[kind]` contains [transforms, brightness values].
func _append_asset_multimeshes(
		holder: Node3D,
		definitions: Array[HexFeature],
		placements: Array,
		name_prefix: String
) -> Node3D:
	for kind in mini(definitions.size(), placements.size()):
		var definition: HexFeature = definitions[kind]
		if definition == null or definition.mesh == null:
			continue

		var transforms: Array = placements[kind][0]
		if transforms.is_empty():
			continue

		if holder == null:
			holder = Node3D.new()

		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = definition.mesh
		multimesh.instance_count = transforms.size()

		var shades: PackedFloat32Array = placements[kind][1]
		for instance_index in transforms.size():
			multimesh.set_instance_transform(instance_index, transforms[instance_index])
			multimesh.set_instance_color(
					instance_index,
					Color(shades[instance_index], shades[instance_index], shades[instance_index])
			)

		var instance := MultiMeshInstance3D.new()
		instance.name = "%s_%d" % [name_prefix, kind]
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
				if definition.cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Measured from the chunk's items' centre: whole chunks drop out.
		instance.visibility_range_end = definition.draw_distance
		holder.add_child(instance)

	return holder


## What can be placed: the regions, then open_ground, farmland and the
## features, each with its models.
class SceneryKind:
	var definition: HexFeature
	var models: Array[SceneryModel] = []
	## Near meshes with their materials, one per model.
	var meshes: Array[Mesh] = []
	## How far the lowest point of each model is below its origin.
	var feet := PackedFloat32Array()
	var total_weight := 0.0
	## Index of the landmark among the models (-1 for none).
	var landmark := -1

	func add(model: SceneryModel) -> void:
		models.append(model)
		meshes.append(model.near_mesh())
		feet.append(-model.mesh.get_aabb().position.y)


var _scenery_kinds: Array[SceneryKind] = []


func _find_scenery_kinds() -> Array[SceneryKind]:
	var kinds: Array[SceneryKind] = []
	var definitions: Array[HexFeature] = regions.duplicate()
	definitions.append(open_ground)
	definitions.append(farmland)
	# Features with a plain mesh are placed by _place_features().
	for feature in features:
		definitions.append(feature if feature != null and not feature.models.is_empty() else null)
	for definition in definitions:
		var kind := SceneryKind.new()
		kind.definition = definition
		if definition != null:
			for model in definition.scenery_models():
				if model == null or model.mesh == null or model.weight <= 0.0:
					continue
				kind.add(model)
				kind.total_weight += model.weight
			if definition.landmark != null and definition.landmark.mesh != null:
				kind.landmark = kind.models.size()
				kind.add(definition.landmark)
		kinds.append(kind)
	return kinds


## Adds the scattered items: per model, one MultiMeshInstance3D for each of its
## detail levels, each drawn over its own range of distances.
func _append_scenery(holder: Node3D, placements: Array) -> Node3D:
	for index in placements.size():
		var kind := _scenery_kinds[index]
		for m in kind.models.size():
			var placed: Array = placements[index][m]
			var transforms: Array = placed[0]
			if transforms.is_empty():
				continue
			if holder == null:
				holder = Node3D.new()
			var model := kind.models[m]
			var levels: Array = [[kind.meshes[m], 0.0, true]]
			for lod in model.lods:
				if lod != null and lod.mesh != null:
					levels.append([lod.mesh, lod.from_distance * hex_size, lod.cast_shadows])
			var multimeshes: Array[MultiMesh] = []
			for n in levels.size():
				var multimesh := MultiMesh.new()
				multimesh.transform_format = MultiMesh.TRANSFORM_3D
				multimesh.use_colors = true
				multimesh.mesh = levels[n][0]
				multimesh.instance_count = transforms.size()
				for i in transforms.size():
					multimesh.set_instance_transform(i, transforms[i])
					multimesh.set_instance_color(i, placed[1][i])
				multimeshes.append(multimesh)
				var instance := MultiMeshInstance3D.new()
				instance.name = "Scenery_%d_%d_%d" % [index, m, n]
				instance.multimesh = multimesh
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
						if kind.definition.cast_shadows and levels[n][2] \
						else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				instance.visibility_range_begin = levels[n][1]
				instance.visibility_range_end = levels[n + 1][1] if n + 1 < levels.size() \
						else kind.definition.draw_distance
				holder.add_child(instance)
			for i in transforms.size():
				var hex: Vector2i = placed[2][i]
				if not _scenery_items.has(hex):
					_scenery_items[hex] = []
				_scenery_items[hex].append([multimeshes, i, transforms[i]])
	return holder


## Keeps scenery off some spots, such as the road or a tower's base: `cleared`
## gives, per hex, an Array of [points: PackedVector2Array, radius: float],
## and that hex's items within `radius` of the line through `points` (map space
## X/Z) are hidden. Replaces what this `layer` cleared before; items come back
## when nothing clears them any more.
func set_clearings(layer: StringName, cleared: Dictionary) -> void:
	var before: Dictionary = _clearings.get(layer, {})
	_clearings[layer] = cleared
	for hex: Vector2i in before:
		if not cleared.has(hex):
			_apply_clearings(hex)
	for hex: Vector2i in cleared:
		if before.get(hex) != cleared[hex]:
			_apply_clearings(hex)


func _apply_clearings(hex: Vector2i) -> void:
	var clearings: Array = []
	for layer: StringName in _clearings:
		clearings.append_array(_clearings[layer].get(hex, []))
	for item: Array in _scenery_items.get(hex, []) + _wall_items.get(hex, []):
		var transform: Transform3D = item[2]
		var point := Vector2(transform.origin.x, transform.origin.z)
		for clearing: Array in clearings:
			if _is_near_line(point, clearing[0], clearing[1]):
				# Nothing to draw at size 0.
				transform = Transform3D(Basis.from_scale(Vector3.ZERO), transform.origin)
				break
		for multimesh: MultiMesh in item[0]:
			multimesh.set_instance_transform(item[1], transform)


static func _is_near_line(point: Vector2, line: PackedVector2Array, radius: float) -> bool:
	if line.size() == 1:
		return point.distance_to(line[0]) < radius
	for i in line.size() - 1:
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, line[i], line[i + 1])) < radius:
			return true
	return false


## Where the items of these hexes' features go: per feature, [transforms,
## brightness per item]. Each hex's items come from a random generator seeded
## by the hex alone and are tried in the same order every time, so they only
## move if this hex or its neighbours change.
func _place_features(hexes: Array) -> Array:
	var items: Array = []
	for kind in features.size():
		items.append([[], PackedFloat32Array()])
	var rng := RandomNumberGenerator.new()
	for hex: Vector2i in hexes:
		var kind := _feature_id(hex) - 1
		var level := grid.get_height(hex)
		if kind < 0 or kind >= features.size() or level <= 0:
			continue
		var feature := features[kind]
		if feature == null or feature.mesh == null or not feature.models.is_empty():
			continue
		# Only on the hex's flat top, inside any ledges and bevels.
		var top := _top_polygon(hex)
		var centre := grid.axial_to_world(hex)
		# The smooth style: only hexes with a slope or shore in them need
		# their items checked.
		var area: HexShape.Area = null
		if _is_smooth() and not HexShape.is_level_around(grid, hex):
			area = HexShape.Area.new(grid, hex)
		var foot := -feature.mesh.get_aabb().position.y
		rng.seed = hash(Vector3i(hex.x, hex.y, kind))
		var count := rng.randi_range(feature.min_count, maxi(feature.max_count, feature.min_count))
		var placed := 0
		for attempt in count * 4:
			if placed == count:
				break
			var angle := rng.randf() * TAU
			var reach := sqrt(rng.randf()) * feature.spread * hex_size
			var scale := rng.randf_range(feature.min_scale, feature.max_scale) * hex_size
			var turn := rng.randf() * TAU if feature.random_turn else 0.0
			var shade := 1.0 + rng.randf_range(-feature.color_variation, feature.color_variation)
			var point := Vector2(centre.x + cos(angle) * reach, centre.z + sin(angle) * reach)
			if not Geometry2D.is_point_in_polygon(point, top):
				continue
			if area != null and not area.flat and not _is_flat_at(point, level, area):
				continue
			# On the smooth style's flat ground the height is known.
			var ground := HexShape.height_of(grid.shape, level) + grid.surface_offset(point) \
					if _is_smooth() else grid.surface_y(point, level)
			items[kind][0].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale),
					Vector3(point.x, ground + foot * scale, point.y)))
			items[kind][1].append(shade)
			placed += 1
	return items

## Candidate spots per region item (see _place_regions()).
const OVERSAMPLE := 1.5


## Where the scenery of these hexes goes: per scenery kind and model,
## [transforms, colours, hexes]. Items are spread by position over the
## whole region, not hex by hex: candidate spots come from a jittered grid in
## map space (OVERSAMPLE spots per item at max_count per hex), and each spot is kept by its own
## hashed dice roll against a density that drifts between min_count and
## max_count in patches (clump_size, patchiness) and fades out near the region's edge
## (edge_fade). Spots on steep ground (max_slope) or off flat ground are
## skipped. Each spot belongs to the hex it falls in, so chunks are built
## separately, and repainting a hex only changes the items in and next to it.
func _place_regions(hexes: Array) -> Array:
	var items: Array = []
	var noises: Array[FastNoiseLite] = []
	for kind in _scenery_kinds.size():
		var per_model: Array = []
		for model in _scenery_kinds[kind].models:
			per_model.append([[], PackedColorArray(), []])
		items.append(per_model)
		var noise := FastNoiseLite.new()
		noise.seed = 7919 * (kind + 1)
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		var definition := _scenery_kinds[kind].definition
		noise.frequency = 1.0 / maxf((definition.clump_size if definition != null else 2.0)
				* HexGrid.SQRT3 * hex_size, 0.01)
		noises.append(noise)
	var hex_area := 1.5 * HexGrid.SQRT3 * hex_size * hex_size
	var rng := RandomNumberGenerator.new()
	for hex: Vector2i in hexes:
		var id := _scenery_region_id(hex)
		var kind := _scenery_kind_at(hex, id)
		var level := grid.get_height(hex)
		if kind < 0 or kind >= _scenery_kinds.size() or level <= 0:
			continue
		var scenery := _scenery_kinds[kind]
		var region := scenery.definition
		if scenery.models.is_empty():
			continue
		if region.layout == HexFeature.Layout.BUILDINGS:
			_place_buildings(hex, kind, level, items[kind])
			continue
		if region.layout == HexFeature.Layout.EDGES:
			_place_edges(hex, kind, level, items[kind])
			continue
		if region.max_count <= 0:
			continue
		var outline := grid.corners_2d(hex)
		# Edges where the region ends (another region, a feature, water, the
		# map's edge), for the fade.
		var ends: Array[int] = []
		for k in 6:
			var other: Vector2i = hex + HexGrid.DIRECTIONS[k]
			if not grid.has_hex(other) or _scenery_region_id(other) != id:
				ends.append(k)
		var area: HexShape.Area = null
		if _is_smooth() and not HexShape.is_level_around(grid, hex):
			area = HexShape.Area.new(grid, hex)
		var fade := region.edge_fade * hex_size
		var thin := float(region.min_count) / float(maxi(region.max_count, 1))
		# More spots than items, each kept less often: random enough not to
		# show rows, still never in a heap.
		var spacing := sqrt(hex_area / (region.max_count * OVERSAMPLE))
		var low := outline[0]
		var high := outline[0]
		for corner in outline:
			low = Vector2(minf(low.x, corner.x), minf(low.y, corner.y))
			high = Vector2(maxf(high.x, corner.x), maxf(high.y, corner.y))
		for i in range(floori(low.x / spacing), floori(high.x / spacing) + 1):
			for j in range(floori(low.y / spacing), floori(high.y / spacing) + 1):
				# Every grid cell has one spot of its own, the same wherever it
				# is asked from. Kept inside the middle of its cell, so spots
				# never crowd.
				rng.seed = hash(Vector3i(i, j, kind))
				var point := Vector2((i + rng.randf_range(0.05, 0.95)) * spacing,
						(j + rng.randf_range(0.05, 0.95)) * spacing)
				var keep := rng.randf()
				var scale := rng.randf_range(region.min_scale, region.max_scale) * hex_size
				var turn := rng.randf() * TAU if region.random_turn else 0.0
				var shade := 1.0 + rng.randf_range(-region.color_variation, region.color_variation)
				var kind_roll := rng.randf()
				var tint_roll := rng.randi()
				if not Geometry2D.is_point_in_polygon(point, outline):
					continue
				var patch := noises[kind].get_noise_2d(point.x, point.y) * 0.5 + 0.5
				var density := lerpf(thin, 1.0, pow(patch, region.patchiness)) / OVERSAMPLE
				if fade > 0.0 and not ends.is_empty():
					var edge := INF
					for k in ends:
						var on := Geometry2D.get_closest_point_to_segment(point, outline[k],
								outline[(k + 1) % 6])
						edge = minf(edge, point.distance_to(on))
					# Wobbled, so the edge isn't a clean line either.
					edge += (patch - 0.5) * fade
					density *= smoothstep(0.0, fade, edge)
				if keep >= density:
					continue
				var ground := _scenery_ground(point, hex, level, area, region.max_slope)
				if is_nan(ground):
					continue
				# Models keep to patches of their own, a little mixed where
				# they meet.
				var share := noises[kind].get_noise_2d(point.y * 0.6 + 913.0, point.x * 0.6 - 517.0)
				share = clampf(share * 1.4 + 0.5 + (kind_roll - 0.5) * 0.3, 0.0, 0.9999)
				var m := _model_at(scenery, share)
				var model := scenery.models[m]
				var tint := Color.WHITE
				if not model.tints.is_empty():
					tint = model.tints[tint_roll % model.tints.size()].srgb_to_linear()
				var placed: Array = items[kind][m]
				placed[0].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale),
						Vector3(point.x, ground + scenery.feet[m] * scale, point.y)))
				placed[1].append(Color(tint.r * shade, tint.g * shade, tint.b * shade))
				placed[2].append(hex)
	return items


## Which of _scenery_kinds a hex has: its feature's, the fields', its painted
## region's (`region_id`), or open_ground's.
func _scenery_kind_at(hex: Vector2i, region_id: int) -> int:
	var feature := _feature_id(hex)
	if feature > 0:
		return regions.size() + 1 + feature
	if _farm_cells.has(hex):
		return regions.size() + 1
	return region_id - 1 if region_id > 0 else regions.size()


## Adds one item to a scenery kind's `placed` lists (see _place_regions()).
func _place_item(placed: Array, scenery: SceneryKind, m: int, hex: Vector2i, point: Vector2,
		level: int, scale: float, turn: float, rng: RandomNumberGenerator) -> void:
	var model := scenery.models[m]
	var tint := Color.WHITE
	if not model.tints.is_empty():
		tint = model.tints[rng.randi() % model.tints.size()].srgb_to_linear()
	var variation := scenery.definition.color_variation
	var shade := 1.0 + rng.randf_range(-variation, variation)
	placed[m][0].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale),
			Vector3(point.x, grid.surface_y(point, level) + scenery.feet[m] * scale, point.y)))
	placed[m][1].append(Color(tint.r * shade, tint.g * shade, tint.b * shade))
	placed[m][2].append(hex)


## Buildings on one hex: each a random spot at least `spacing` from the
## others, square to one of the hex's sides, inside `spread` of the hex. The
## landmark stands towards a corner, clear of any road through the middles of
## the sides.
func _place_buildings(hex: Vector2i, kind: int, level: int, placed: Array) -> void:
	var scenery := _scenery_kinds[kind]
	var definition := scenery.definition
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(hex.x, hex.y, kind))
	var world := grid.axial_to_world(hex)
	var centre := Vector2(world.x, world.z)
	var gap := definition.spacing * hex_size
	var spots: Array[Vector2] = []
	var landmark_at := Vector2.INF
	if scenery.landmark >= 0 and _landmark_cells.has(hex):
		var corner := rng.randi() % 6
		landmark_at = centre + Vector2.from_angle(corner * TAU / 6.0) * 0.48 * hex_size
		_place_item(placed, scenery, scenery.landmark, hex, landmark_at, level,
				definition.landmark_scale * hex_size, (corner + 0.5) * TAU / 6.0, rng)
	var outline := grid.corners_2d(hex)
	for i in outline.size():
		outline[i] = centre.lerp(outline[i], definition.spread)
	var count := rng.randi_range(definition.min_count, maxi(definition.min_count, definition.max_count))
	for attempt in count * 12:
		if spots.size() == count:
			break
		var point := centre + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * hex_size
		if not Geometry2D.is_point_in_polygon(point, outline) \
				or point.distance_to(landmark_at) < gap * 1.7 \
				or spots.any(func(other: Vector2) -> bool: return other.distance_to(point) < gap):
			continue
		spots.append(point)
		var turn := (rng.randi() % 6) * TAU / 6.0
		if definition.random_turn:
			turn += rng.randf_range(-0.2, 0.2)
		_place_item(placed, scenery, _model_at(scenery, rng.randf()), hex, point, level,
				rng.randf_range(definition.min_scale, definition.max_scale) * hex_size, turn, rng)


## Rows along the edges of a hex where its ground ends (hedges round fields).
func _place_edges(hex: Vector2i, kind: int, level: int, placed: Array) -> void:
	var scenery := _scenery_kinds[kind]
	var definition := scenery.definition
	var world := grid.axial_to_world(hex)
	var centre := Vector2(world.x, world.z)
	var corners := grid.corners_2d(hex)
	var count := maxi(roundi(1.0 / definition.spacing), 1)
	var rng := RandomNumberGenerator.new()
	for k in 6:
		if ground_at(hex + HexGrid.DIRECTIONS[k]) == definition.ground:
			continue
		rng.seed = hash([hex, k, kind])
		var a := centre.lerp(corners[k], 0.95)
		var b := centre.lerp(corners[(k + 1) % 6], 0.95)
		for n in count:
			var point := a.lerp(b, (n + rng.randf_range(0.2, 0.8)) / count)
			# A gap here and there.
			if rng.randf() < 0.15:
				continue
			_place_item(placed, scenery, _model_at(scenery, rng.randf()), hex, point, level,
					rng.randf_range(definition.min_scale, definition.max_scale) * hex_size,
					rng.randf() * TAU, rng)


## The model at `share` (0 to 1) of the models laid end to end by weight.
static func _model_at(scenery: SceneryKind, share: float) -> int:
	var left := share * scenery.total_weight
	for m in scenery.models.size():
		if m == scenery.landmark:
			break
		left -= scenery.models[m].weight
		if left < 0.0:
			return m
	return maxi((scenery.landmark if scenery.landmark >= 0 else scenery.models.size()) - 1, 0)


## Height of the ground for an item at `point` in `hex`, or NAN where it
## shouldn't stand: steeper than max_slope degrees (smooth style), or off
## the flat ground (the other styles: not on a slope or cliff between hexes).
func _scenery_ground(point: Vector2, hex: Vector2i, level: int, area: HexShape.Area,
		max_slope: float) -> float:
	if _is_smooth():
		if area == null or area.flat:
			return HexShape.height_of(grid.shape, level) + grid.surface_offset(point)
		var step := 0.05 * hex_size
		var here := HexShape.ground_y(grid, point, area)
		var dx := HexShape.ground_y(grid, point + Vector2(step, 0.0), area) - here
		var dz := HexShape.ground_y(grid, point + Vector2(0.0, step), area) - here
		var normal := Vector3(-dx, step, -dz).normalized()
		if normal.y < cos(deg_to_rad(max_slope)):
			return NAN
		if grid.water_y > -INF and here < grid.water_y + 0.02 * hex_size:
			return NAN
		return here + grid.surface_offset(point)
	if not Geometry2D.is_point_in_polygon(point, _top_polygon(hex)):
		# Between the flat tops: fine where the neighbour is on the same level
		# (the ground runs on flat), not on a slope or cliff.
		var outline := grid.corners_2d(hex)
		var margin := (1.0 - core_size) * 0.866 * hex_size if _is_terraced() else 0.0 if board != null else bevel_size
		for k in 6:
			var other: Vector2i = hex + HexGrid.DIRECTIONS[k]
			if grid.get_height(other) == level:
				continue
			var on := Geometry2D.get_closest_point_to_segment(point, outline[k], outline[(k + 1) % 6])
			if point.distance_to(on) < margin + 0.02 * hex_size:
				return NAN
	return grid.surface_y(point, level)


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
