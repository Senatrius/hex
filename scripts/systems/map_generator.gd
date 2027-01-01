@tool
class_name MapGenerator
extends Node3D

signal sites_changed
signal regions_changed

const SEA_MARGIN := 200.0
const STREAM_FROM := 16000
const STREAM_REACH := 110
const NOWHERE := Vector2i(1 << 30, 1 << 30)

const FIELD_REACH := 3

@export_category("Grid")
## The painted map: its size and every cell's level.
@export var map_data: HexMapData
@export var hex_size: float = 0.5
@export var level_count: int = 20
@export var height_step: float = 1.0

@export_category("Board")
## How the ground, grid and water look (see BoardStyle).
@export var board: BoardStyle = preload("res://resources/board/default.tres")
## Scenery on land with no region or feature painted on it (lone trees).
@export var open_ground: HexFeature
## The fields round settlements (HexFeature.fields): their ground and hedges.
## Only for looks: roads and towers can go on them.
@export var farmland: HexFeature
## Height differences of this many levels or more are cliffs; smaller ones are
## steps.
@export_range(2, 10) var cliff_levels: int = 3

@export_category("Water")
## Where the surface is between the sea floor (0) and level 1 (1).
@export_range(0.05, 0.95, 0.01) var water_height: float = 0.6
## How far below level 0 the sea floor is, in levels.
@export_range(0.25, 4.0, 0.05) var sea_depth: float = 1.0

@export_category("Features")
## What can be painted on hexes: map data feature 1 is the first of these, and
## so on. Items are placed the same way every time (see HexFeature).
@export var features: Array[HexFeature] = [
	preload("res://resources/features/settlement.tres"),
	preload("res://resources/features/treasure.tres"),
	preload("res://resources/features/capital.tres"),
	preload("res://resources/features/toll_booth.tres"),
	preload("res://resources/features/grove.tres"),
	preload("res://resources/features/loose_cliff.tres"),
	preload("res://resources/features/oil_seep.tres"),
	preload("res://resources/features/lightning_pylon.tres"),
	preload("res://resources/features/watchtower.tres"),
	preload("res://resources/features/camp_spot.tres"),
	preload("res://resources/features/crystal.tres"),
	preload("res://resources/features/giant_bones.tres")
]
@export_category("Regions")
@export var regions: Array[HexFeature] = []

@export_category("Chunks")
## Side length of a terrain chunk in world units. Every chunk is its own mesh,
## so chunks outside the camera view are not drawn, and painting rebuilds only
## the chunks it touches. Fewer, bigger chunks mean fewer draw calls.
@export_range(8.0, 256.0) var chunk_size: float = 64.0

@export_tool_button("Regenerate map")
var regen = regenerate

var grid: HexGrid
var sites: Array[MapSite] = []
var site_cells: Dictionary[Vector2i, int] = {}
var landmarks: Dictionary[Vector2i, HexFeature] = {}
var rooted: Dictionary[Vector2i, bool] = {}
var camp_spots: Array[Vector2i] = []
var map_regions: Array[MapRegion] = []:
	get:
		_find_regions()
		return map_regions
var region_cells: Dictionary[Vector2i, int] = {}:
	get:
		_find_regions()
		return region_cells
var _are_regions_stale := true

var _terrain: Node3D
var _site_walls: Node3D
var _board_cells: BoardCells
var _board_water: MeshInstance3D
var _mist: WaterfallMist
var _tide_material: ShaderMaterial
var _calm_material: ShaderMaterial
var _map_blend := 0.0
var _scenery_items: Dictionary[Vector2i, Array] = {}
var _wall_items: Dictionary[Vector2i, Array] = {}
var _farm_cells: Dictionary[Vector2i, bool] = {}
var _town_items: Dictionary[Vector2i, Array] = {}
var _town_plans: Dictionary[int, TownPlan] = {}
var _town_landmarks: Node3D
var _gate_ways: Array[Array] = []
var _gates: Node3D
var _grown_cells: Dictionary[Vector2i, int] = {}
var _clearings: Dictionary[StringName, Dictionary] = {}
var _material: ShaderMaterial
var _chunk_hexes_wide := 8
var _chunk_hexes: Dictionary[Vector2i, Array] = {}
var _chunk_nodes: Dictionary[Vector2i, MeshInstance3D] = {}
var _feature_nodes: Dictionary[Vector2i, Node3D] = {}
var _pending_cells: Dictionary[Vector2i, bool] = {}
var _is_streaming := false
var _dressed: Dictionary[Vector2i, bool] = {}
var _undressed: Array[Vector2i] = []
var _streamed_round := NOWHERE
var _placing: Array[Vector2i] = []
var _placed: Array = []
var _placing_task := -1
var _are_sites_stale := false
var _pending_features: Dictionary[Vector2i, bool] = {}
var _update_queued := false


func _ready() -> void:
	set_process(false)
	regenerate()


func _exit_tree() -> void:
	if _placing_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_placing_task)
		_placing_task = -1


func _process(_delta: float) -> void:
	_stream_scenery()


func regenerate() -> void:
	if board == null:
		printerr("MapGenerator: set a board style.")
		return
	if map_data == null:
		printerr("MapGenerator: set map_data.")
		return
	grid = HexGrid.from_data(map_data, level_count, hex_size, height_step)
	_grown_cells.clear()
	grid.cliff_levels = cliff_levels
	grid.water_y = water_surface_y()
	for hex in _painted_hexes(map_data.regions):
		_fill_hex(hex)
	_build_terrain()


func board_cells() -> BoardCells:
	return _board_cells


func set_map_blend(blend: float) -> void:
	_map_blend = blend
	if _material == null:
		return
	_material.set_shader_parameter(&"map_blend", blend)
	if _board_water != null:
		(_board_water.material_override as ShaderMaterial).set_shader_parameter(&"map_blend", blend)
		(_mist.material_override as ShaderMaterial).set_shader_parameter(&"map_blend", blend)
	for material in _scenery_materials():
		material.set_shader_parameter(&"map_blend", blend)
	_show_scenery()


func _show_scenery() -> void:
	for chunk in _feature_nodes:
		_feature_nodes[chunk].visible = _map_blend < 1.0
	if _site_walls != null:
		_site_walls.visible = _map_blend < 0.5
		_town_landmarks.visible = _map_blend < 1.0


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


func update_cells(hexes: Array[Vector2i]) -> void:
	if grid == null:
		return
	for hex in hexes:
		_pending_cells[hex] = true
	_are_sites_stale = true
	_queue_update()


func update_features(hexes: Array[Vector2i]) -> void:
	_are_sites_stale = true
	_queue_scenery_update(hexes)


func _is_lake(hex: Vector2i) -> bool:
	var painted := _region_definition(_region_id(hex))
	return painted != null and painted.ground == HexFeature.Ground.WATER


func _is_ice(hex: Vector2i) -> bool:
	var painted := region_definition_at(hex)
	return painted != null and painted.ground == HexFeature.Ground.ICE


func _fill_hex(hex: Vector2i) -> void:
	grid.lakes.erase(hex)
	grid.ice.erase(hex)
	if _is_lake(hex):
		grid.lakes[hex] = true
	elif _is_ice(hex):
		grid.ice[hex] = true


func update_regions(hexes: Array[Vector2i]) -> void:
	if grid != null:
		update_cells(hexes.filter(func(hex: Vector2i) -> bool:
			return _is_lake(hex) != grid.lakes.has(hex) or _is_ice(hex) != grid.ice.has(hex)))
	_queue_scenery_update(hexes)


func _queue_scenery_update(hexes: Array[Vector2i]) -> void:
	if grid == null:
		return
	for hex in hexes:
		_pending_features[hex] = true
	_queue_update()


func _build_terrain() -> void:
	_finish_placing()
	if _terrain != null:
		_terrain.queue_free()
	_chunk_nodes.clear()
	_feature_nodes.clear()
	_scenery_items.clear()
	_dressed.clear()
	_undressed.clear()
	_streamed_round = NOWHERE

	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	_site_walls = Node3D.new()
	_site_walls.name = "SiteWalls"
	_terrain.add_child(_site_walls)
	_town_landmarks = Node3D.new()
	_town_landmarks.name = "TownLandmarks"
	_terrain.add_child(_town_landmarks)
	_update_sites()
	_update_regions()
	_update_farmland()
	_make_board()
	_scenery_kinds = _find_scenery_kinds()
	for material in _scenery_materials():
		material.set_shader_parameter(&"snow_cap", board.snow_cap)
		material.set_shader_parameter(&"cloud_strength", board.cloud_shadows)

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
	_is_streaming = grid.heights.size() > STREAM_FROM and not Engine.is_editor_hint()
	set_process(_is_streaming)
	if not _is_streaming:
		_start_placing(chunks)
	_finish_placing()


func _make_board() -> void:
	_board_cells = BoardCells.new()
	_board_cells.update(grid, ground_at, rooted)
	_material = board.terrain_material()
	_material.set_shader_parameter(&"cliff_levels", float(cliff_levels))
	_material.set_shader_parameter(&"level_height", height_step)
	_material.set_shader_parameter(&"map_blend", _map_blend)
	_board_cells.apply(_material, grid)
	var sea := board.water_material()
	sea.set_shader_parameter(&"map_blend", _map_blend)
	_board_cells.apply(sea, grid)
	_calm_material = sea
	_tide_material = null
	_board_water = MeshInstance3D.new()
	_board_water.name = "Water"
	_board_water.mesh = BoardTerrain.water_mesh(grid, SEA_MARGIN)
	_board_water.material_override = sea
	_board_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_board_water.position.y = water_surface_y()
	_board_water.layers |= ZoomScale.MAP_LAYER
	_terrain.add_child(_board_water)
	_mist = WaterfallMist.make(board.noise_tex)
	_terrain.add_child(_mist)
	_mist.lay(grid)


func ground_at(hex: Vector2i) -> int:
	var feature := _feature_id(hex)
	if feature > 0 and feature <= features.size() and features[feature - 1] != null:
		return features[feature - 1].ground
	if _farm_cells.has(hex):
		return farmland.ground
	var region := region_definition_at(hex)
	return region.ground if region != null else HexFeature.Ground.GRASS


func _chunk_of(hex: Vector2i) -> Vector2i:
	var offset := HexGrid.axial_to_offset(hex)
	return Vector2i(floori(float(offset.x) / _chunk_hexes_wide),
			floori(float(offset.y) / _chunk_hexes_wide))


func _build_chunks(chunks: Array[Vector2i]) -> void:
	var results: Array = []
	results.resize(chunks.size())
	var mutex := Mutex.new()
	var built_grid := grid
	var hexes_of := _chunk_hexes
	var floor_y := minf(-sea_depth * height_step, 0.0)
	var build_one := func(index: int) -> void:
		var arrays := BoardTerrain.build_chunk(built_grid, hexes_of.get(chunks[index], []), floor_y)
		mutex.lock()
		results[index] = arrays
		mutex.unlock()
	var task := WorkerThreadPool.add_group_task(build_one, chunks.size(), -1, false,
			"Terrain chunks")
	WorkerThreadPool.wait_for_group_task_completion(task)

	for index in chunks.size():
		var chunk := chunks[index]
		var instance: MeshInstance3D = _chunk_nodes.get(chunk)
		if results[index].is_empty():
			if instance != null:
				instance.queue_free()
				_chunk_nodes.erase(chunk)
			continue
		if instance == null:
			instance = MeshInstance3D.new()
			instance.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
			instance.material_override = _material
			instance.layers |= ZoomScale.MAP_LAYER
			_terrain.add_child(instance)
			_chunk_nodes[chunk] = instance
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, results[index])
		instance.mesh = mesh


func water_surface_y() -> float:
	return lerpf(-sea_depth * height_step, height_step, water_height)


func set_tide(share: float, level: int, depth: float) -> float:
	if _board_water == null:
		return 0.0
	var rise := (grid.level_to_y(level) + depth * height_step - water_surface_y()) * share
	_board_water.position.y = water_surface_y() + rise
	if share > 0.0 and _tide_material == null:
		_tide_material = _calm_material.duplicate()
		_tide_material.shader = preload("res://assets/shaders/board/board_tide.gdshader")
		_tide_material.set_shader_parameter(&"flooded", float(level))
	var material := _tide_material if share > 0.0 else _calm_material
	if _board_water.material_override != material:
		material.set_shader_parameter(&"map_blend", _map_blend)
		_board_water.material_override = material
	return rise


func _queue_update() -> void:
	if not _update_queued:
		_update_queued = true
		_apply_pending.call_deferred()


func _apply_pending() -> void:
	_update_queued = false
	_finish_placing()
	if grid == null or _terrain == null:
		_pending_cells.clear()
		_pending_features.clear()
		return
	var terrain_chunks := {}
	var feature_chunks := {}
	var touched: Array[Vector2i] = []
	touched.assign(_pending_cells.keys())
	for hex: Vector2i in _pending_features:
		for other in HexGrid.within(hex, EDGE_REACH):
			if grid.has_hex(other):
				feature_chunks[_chunk_of(other)] = true
				touched.append(other)
	_pending_features.clear()
	for hex: Vector2i in _pending_cells:
		if not grid.has_hex(hex):
			continue
		var offset := HexGrid.axial_to_offset(hex)
		grid.heights[hex] = mini(map_data.get_level(offset.x, offset.y), level_count)
		_fill_hex(hex)
		terrain_chunks[_chunk_of(hex)] = true
		for direction in HexGrid.DIRECTIONS:
			if grid.has_hex(hex + direction):
				terrain_chunks[_chunk_of(hex + direction)] = true
		if _region_layer_id(hex) != 0:
			for other in HexGrid.within(hex, EDGE_REACH):
				if grid.has_hex(other):
					feature_chunks[_chunk_of(other)] = true
	_pending_cells.clear()
	var chunks: Array[Vector2i] = []
	chunks.assign(terrain_chunks.keys())
	if not chunks.is_empty():
		_build_chunks(chunks)
		_mist.lay(grid)
	for chunk in chunks:
		feature_chunks[chunk] = true
	if feature_chunks.is_empty():
		return
	if _are_sites_stale:
		_update_sites()
	_update_regions()
	for hex in _update_farmland():
		feature_chunks[_chunk_of(hex)] = true
		touched.append(hex)
	var feature_list: Array[Vector2i] = []
	feature_list.assign(feature_chunks.keys())
	if _is_streaming:
		feature_list = feature_list.filter(func(chunk: Vector2i) -> bool: return _dressed.has(chunk))
	_start_placing(feature_list)
	_finish_placing()
	_board_cells.change(grid, ground_at, rooted, touched)


func _update_sites() -> void:
	_are_sites_stale = false
	sites.clear()
	site_cells.clear()
	landmarks.clear()
	rooted.clear()
	camp_spots.clear()
	for hex in _painted_hexes(map_data.features):
		var painted := _feature(_feature_id(hex))
		if painted != null and painted.site == HexFeature.Site.LANDMARK:
			landmarks[hex] = painted
			if painted.roots > 0:
				for other in HexGrid.within(hex, painted.roots):
					rooted[other] = true
			continue
		if painted != null and painted.site == HexFeature.Site.CAMP:
			camp_spots.append(hex)
			continue
		if site_cells.has(hex) or _grown_cells.has(hex):
			continue

		var feature_id := _feature_id(hex)
		var feature := _site_feature(feature_id)
		if feature == null:
			continue
		var site := MapSite.new()
		site.index = sites.size()
		site.feature = feature
		site.income = feature.reward
		var open: Array[Vector2i] = [hex]
		site_cells[hex] = site.index
		while not open.is_empty():
			var cell: Vector2i = open.pop_back()
			site.cells.append(cell)
			if _grown_cells.has(cell):
				site.grown.append(cell)
			for direction in HexGrid.DIRECTIONS:
				var next := cell + direction
				if not site_cells.has(next) and grid.has_hex(next) \
						and _feature_id(next) == feature_id:
					site_cells[next] = site.index
					open.append(next)
		sites.append(site)
	_town_items.clear()
	var before := _town_plans
	_town_plans = {}
	for site in sites:
		_plan_town(site, before)
	_build_walls()
	sites_changed.emit()
	show_landmarks()


func grow_site(site: MapSite, hex: Vector2i) -> void:
	if site_cells.has(hex) or not grid.has_hex(hex):
		return
	_grown_cells[hex] = features.find(site.feature) + 1
	site.cells.append(hex)
	site.grown.append(hex)
	site_cells[hex] = site.index
	_farm_cells.erase(hex)
	_plan_town(site)
	_build_walls()
	var chunks: Array[Vector2i] = [_chunk_of(hex)]
	for direction in HexGrid.DIRECTIONS:
		if grid.has_hex(hex + direction) and not chunks.has(_chunk_of(hex + direction)):
			chunks.append(_chunk_of(hex + direction))
	_finish_placing()
	_start_placing(chunks)
	_finish_placing()
	_board_cells.change(grid, ground_at, rooted, [hex])


func _plan_town(site: MapSite, known: Dictionary[int, TownPlan] = {}) -> void:
	if site.feature.town == null:
		return
	var levels := site.cells.map(grid.get_height)
	var key := hash([site.feature, site.cells, site.grown, levels, hex_size])
	_town_plans[key] = known[key] if known.has(key) else TownPlan.new(grid, site)
	_town_items.merge(_town_plans[key].items, true)


func chimneys() -> Array[Vector3]:
	var tops: Array[Vector3] = []
	for plan: TownPlan in _town_plans.values():
		tops.append_array(plan.chimneys())
	return tops


func show_landmarks() -> void:
	for child in _town_landmarks.get_children():
		_town_landmarks.remove_child(child)
		child.free()
	for site in sites:
		var scene := site.landmark
		if scene == null and site.feature.town != null:
			scene = site.feature.town.landmark
		if scene == null:
			continue
		var heart := site.heart(grid)
		var at := grid.axial_to_world(heart)
		at.y = grid.surface_y(Vector2(at.x, at.z), grid.get_height(heart))
		var ahead := Vector3.ZERO
		for direction in HexGrid.DIRECTIONS:
			var way := grid.axial_to_world(heart + direction) - grid.axial_to_world(heart)
			if site.cells.has(heart + direction) and not site.grown.has(heart + direction) \
					and (ahead == Vector3.ZERO or way.z > ahead.z):
				ahead = way
		var landmark := scene.instantiate() as Node3D
		landmark.transform = Transform3D(Basis.looking_at(ahead if ahead != Vector3.ZERO else Vector3.BACK), at)
		_town_landmarks.add_child(landmark)


func _build_walls() -> void:
	if _site_walls == null:
		return
	for child in _site_walls.get_children():
		_site_walls.remove_child(child)
		child.free()
	_gates = null
	_wall_items.clear()
	_site_walls.add_child(SiteWalls.build(grid, sites, _wall_items))
	_build_gates()
	for layer: StringName in _clearings:
		for hex: Vector2i in _clearings[layer]:
			_apply_clearings(hex)


func set_gates(ways: Array[Array]) -> void:
	if ways == _gate_ways:
		return
	_gate_ways = ways
	_build_gates()


func _build_gates() -> void:
	if _gates != null:
		_gates.free()
	var cleared := {}
	_gates = SiteWalls.build_gates(grid, _gate_ways,
			func(hex: Vector2i) -> MapSite: return sites[site_cells[hex]] if site_cells.has(hex) else null, cleared)
	_site_walls.add_child(_gates)
	set_clearings(&"gates", cleared)


func _update_farmland() -> Array[Vector2i]:
	var before := _farm_cells
	_farm_cells = {}
	for site in sites:
		if not site.is_settlement() or farmland == null or site.feature.fields <= 0:
			continue
		var level := grid.get_height(site.heart(grid))
		var near: Dictionary[Vector2i, bool] = {}
		var seen: Dictionary[Vector2i, bool] = {}
		var ring: Array[Vector2i] = site.cells.filter(
				func(hex: Vector2i) -> bool: return not site.grown.has(hex))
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
					if absi(grid.get_height(other) - level) <= 1 and not grid.is_water(other):
						next.append(other)
						if distance > 0:
							near[other] = true
			ring = next
		var starts := near.keys()
		starts.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return hash(a) < hash(b))
		var left := site.feature.fields
		for start: Vector2i in starts:
			var cell := start
			for step in 2 + hash([start, 1]) % 3:
				if left <= 0 or not near.has(cell):
					break
				near.erase(cell)
				_farm_cells[cell] = true
				left -= 1
				cell += HexGrid.DIRECTIONS[hash([cell, 2]) % 6]
	for hex: Vector2i in _farm_cells.keys():
		if _feature_id(hex) != 0 or _region_id(hex) != 0 or HexGrid.DIRECTIONS.any(
				func(direction: Vector2i) -> bool: return site_cells.has(hex + direction)):
			_farm_cells.erase(hex)
	var changed: Array[Vector2i] = []
	for hex in before:
		if not _farm_cells.has(hex):
			changed.append(hex)
	for hex in _farm_cells:
		if not before.has(hex):
			changed.append(hex)
	return changed


func _feature_id(hex: Vector2i) -> int:
	if grid.is_water(hex):
		return 0
	if _grown_cells.has(hex):
		return _grown_cells[hex]
	var offset := HexGrid.axial_to_offset(hex)
	return map_data.get_feature(offset.x, offset.y)

func _region_id(hex: Vector2i) -> int:
	return 0 if grid.get_height(hex) <= 0 else _region_layer_id(hex)


func _region_layer_id(hex: Vector2i) -> int:
	var offset := HexGrid.axial_to_offset(hex)
	return map_data.get_region(offset.x, offset.y)

func _painted_hexes(layer: PackedByteArray) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for index in layer.size():
		if layer[index] != 0:
			@warning_ignore("integer_division")
			hexes.append(HexGrid.offset_to_axial(index % map_data.width, index / map_data.width))
	return hexes


func _feature(feature_id: int) -> HexFeature:
	return features[feature_id - 1] if feature_id > 0 and feature_id <= features.size() else null


func _site_feature(feature_id: int) -> HexFeature:
	var feature := _feature(feature_id)
	return feature if feature != null and feature.site == HexFeature.Site.SETTLEMENT else null


func _update_regions() -> void:
	_are_regions_stale = true
	regions_changed.emit()


func _find_regions() -> void:
	if not _are_regions_stale:
		return
	_are_regions_stale = false
	map_regions.clear()
	region_cells.clear()
	for hex in _painted_hexes(map_data.regions):
		if region_cells.has(hex):
			continue
		var id := _region_id(hex)
		if _region_definition(id) == null:
			continue
		var region := MapRegion.new()
		region.index = map_regions.size()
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


func _scenery_region_id(hex: Vector2i) -> int:
	return 0 if _feature_id(hex) != 0 else _region_id(hex)


func region_definition_at(hex: Vector2i) -> HexFeature:
	return _region_definition(_region_id(hex))


func _region_definition(region_id: int) -> HexFeature:
	if region_id <= 0 or region_id > regions.size():
		return null
	return regions[region_id - 1]

func _start_placing(chunks: Array[Vector2i]) -> void:
	if chunks.is_empty():
		return
	var results: Array = []
	results.resize(chunks.size())
	var mutex := Mutex.new()

	var place := func(index: int) -> void:
		var chunk_hexes: Array = _chunk_hexes.get(chunks[index], [])
		var placed := _place_scenery(chunk_hexes)
		mutex.lock()
		results[index] = placed
		mutex.unlock()

	_placing = chunks
	_placed = results
	_placing_task = WorkerThreadPool.add_group_task(place, chunks.size(), -1, false,
			"Scenery placement")


func _finish_placing() -> void:
	if _placing_task < 0:
		return
	WorkerThreadPool.wait_for_group_task_completion(_placing_task)
	_placing_task = -1
	var chunks := _placing
	var results := _placed
	_placing = []
	_placed = []
	for index in chunks.size():
		var chunk := chunks[index]
		_dressed[chunk] = true
		var old: Node3D = _feature_nodes.get(chunk)
		if old != null:
			old.queue_free()
			_feature_nodes.erase(chunk)

		for hex: Vector2i in _chunk_hexes.get(chunk, []):
			_scenery_items.erase(hex)
		var holder := _make_scenery(results[index])

		if holder != null:
			holder.name = "Scenery_%d_%d" % [chunk.x, chunk.y]
			_terrain.add_child(holder)
			_feature_nodes[chunk] = holder
			holder.visible = _map_blend < 1.0
		for hex: Vector2i in _chunk_hexes.get(chunk, []):
			for layer: StringName in _clearings:
				if _clearings[layer].has(hex):
					_apply_clearings(hex)
					break


func _stream_scenery() -> void:
	if _placing_task >= 0:
		if not WorkerThreadPool.is_group_task_completed(_placing_task):
			return
		_finish_placing()
	var camera := get_viewport().get_camera_3d()
	if camera == null or _terrain == null:
		return
	var round_chunk := _chunk_of(grid.world_to_axial(global_transform.affine_inverse() * camera.global_position))
	if round_chunk != _streamed_round:
		_streamed_round = round_chunk
		_list_undressed()
	if _undressed.is_empty():
		return
	var next: Array[Vector2i] = []
	while next.size() < OS.get_processor_count() and not _undressed.is_empty():
		next.append(_undressed.pop_back())
	_start_placing(next)


func _list_undressed() -> void:
	var reach := ceili(float(STREAM_REACH) / _chunk_hexes_wide)
	for chunk: Vector2i in _dressed.keys():
		if Vector2(chunk - _streamed_round).length() > reach + 3:
			_undress(chunk)
	_undressed.clear()
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var chunk := _streamed_round + Vector2i(x, y)
			if x * x + y * y <= reach * reach and _chunk_hexes.has(chunk) and not _dressed.has(chunk):
				_undressed.append(chunk)
	var middle := _streamed_round
	_undressed.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - middle).length_squared() > (b - middle).length_squared())


func _undress(chunk: Vector2i) -> void:
	_dressed.erase(chunk)
	if _feature_nodes.has(chunk):
		_feature_nodes[chunk].queue_free()
		_feature_nodes.erase(chunk)
	for hex: Vector2i in _chunk_hexes[chunk]:
		_scenery_items.erase(hex)


func settle() -> void:
	_finish_placing()


func meshes() -> Array[Mesh]:
	var found: Dictionary[Mesh, bool] = {}
	for kind in _scenery_kinds:
		for m in kind.models.size():
			found[kind.meshes[m]] = true
			for lod in kind.models[m].lods:
				if lod != null and lod.mesh != null:
					found[lod.mesh] = true
	for feature in features + regions:
		if feature == null:
			continue
		if feature.town != null and feature.town.wall != null:
			var wall := feature.town.wall
			for mesh: Mesh in [wall.piece, wall.post, wall.gate, wall.far_piece]:
				if mesh != null:
					found[mesh] = true
	return found.keys()


class SceneryKind:
	var definition: HexFeature
	var models: Array[SceneryModel] = []
	var meshes: Array[Mesh] = []
	var feet := PackedFloat32Array()
	var total_weight := 0.0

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
	for feature in features:
		var is_shown := feature.town != null or not feature.models.is_empty() \
				or (feature.mesh != null and Engine.is_editor_hint())
		definitions.append(feature if is_shown else null)
	for definition in definitions:
		var kind := SceneryKind.new()
		kind.definition = definition
		if definition != null:
			for model in definition.scenery_models():
				if model == null or model.mesh == null or model.weight <= 0.0:
					continue
				kind.add(model)
				kind.total_weight += model.weight
		kinds.append(kind)
	return kinds


func _make_scenery(placements: Array) -> Node3D:
	var holder: Node3D = null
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
			var hexes: Array = placed[2]
			var first := 0
			for i in range(1, hexes.size() + 1):
				if i == hexes.size() or hexes[i] != hexes[first]:
					_scenery_items.get_or_add(hexes[first], []).append(
							[multimeshes, first, i - first, transforms])
					first = i
	return holder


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
	for items: Array in _scenery_items.get(hex, []):
		for i in range(items[1], items[1] + items[2]):
			_clear_item(items[0], i, items[3][i], clearings)
	for item: Array in _wall_items.get(hex, []):
		_clear_item(item[0], item[1], item[2], clearings)


static func _clear_item(multimeshes: Array[MultiMesh], index: int, transform: Transform3D, clearings: Array) -> void:
	var point := Vector2(transform.origin.x, transform.origin.z)
	for clearing: Array in clearings:
		if _is_near_line(point, clearing[0], clearing[1]):
			transform = Transform3D(Basis.from_scale(Vector3.ZERO), transform.origin)
			break
	for multimesh in multimeshes:
		multimesh.set_instance_transform(index, transform)


static func _is_near_line(point: Vector2, line: PackedVector2Array, radius: float) -> bool:
	if line.size() == 1:
		return point.distance_to(line[0]) < radius
	for i in line.size() - 1:
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, line[i], line[i + 1])) < radius:
			return true
	return false


const OVERSAMPLE := 1.5
const EDGE_REACH := 3
const ROUND: Array[Vector2i] = [Vector2i(0, 0),
	Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1),
	Vector2i(0, 2), Vector2i(1, 1), Vector2i(2, 0), Vector2i(2, -1), Vector2i(2, -2), Vector2i(1, -2),
	Vector2i(0, -2), Vector2i(-1, -1), Vector2i(-2, 0), Vector2i(-2, 1), Vector2i(-2, 2), Vector2i(-1, 2)]
const EDGE_THINNEST := 0.2
const EDGE_LEAST := 0.04


func _place_scenery(hexes: Array) -> Array:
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
	var painted: Dictionary[Vector2i, int] = {}
	var shares: Dictionary[Vector3i, float] = {}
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
		if region.town != null:
			_place_town(hex, kind, level, items[kind])
			continue
		if region.site == HexFeature.Site.LANDMARK:
			rng.seed = hash(hex)
			var middle := grid.axial_to_world(hex)
			_place_item(items[kind], scenery, 0, hex, Vector2(middle.x, middle.z), level,
					region.max_scale * hex_size, 0.0, rng)
			continue
		if region.layout == HexFeature.Layout.EDGES:
			_place_edges(hex, kind, level, items[kind])
			continue
		if region.max_count <= 0:
			continue
		var outline := grid.corners_2d(hex)
		var ends: Array[int] = []
		for k in 6:
			var other: Vector2i = hex + HexGrid.DIRECTIONS[k]
			if not grid.has_hex(other) or _scenery_region_id(other) != id:
				ends.append(k)
		var fade := region.edge_fade * hex_size
		var thickness := _thickness(hex, id, painted, shares) if id != 0 and region.thin_edges > 0.0 \
				else PackedFloat32Array()
		var centre := grid.axial_to_world(hex)
		var thin := float(region.min_count) / float(maxi(region.max_count, 1))
		var spacing := sqrt(hex_area / (region.max_count * OVERSAMPLE))
		var low := outline[0]
		var high := outline[0]
		for corner in outline:
			low = Vector2(minf(low.x, corner.x), minf(low.y, corner.y))
			high = Vector2(maxf(high.x, corner.x), maxf(high.y, corner.y))
		for i in range(floori(low.x / spacing), floori(high.x / spacing) + 1):
			for j in range(floori(low.y / spacing), floori(high.y / spacing) + 1):
				rng.seed = hash(Vector3i(i, j, kind))
				var point := Vector2((i + rng.randf_range(0.05, 0.95)) * spacing,
						(j + rng.randf_range(0.05, 0.95)) * spacing)
				var keep := rng.randf()
				if keep * OVERSAMPLE >= 1.0 or not Geometry2D.is_point_in_polygon(point, outline):
					continue
				var patch := noises[kind].get_noise_2d(point.x, point.y) * 0.5 + 0.5
				var density := lerpf(thin, 1.0, pow(patch, region.patchiness)) / OVERSAMPLE
				if fade > 0.0 and not ends.is_empty():
					var edge := INF
					for k in ends:
						var on := Geometry2D.get_closest_point_to_segment(point, outline[k],
								outline[(k + 1) % 6])
						edge = minf(edge, point.distance_to(on))
					edge += (patch - 0.5) * fade
					density *= smoothstep(0.0, fade, edge)
				if not thickness.is_empty():
					density *= lerpf(1.0, _thickness_at(point - Vector2(centre.x, centre.z), thickness),
							region.thin_edges)
				if keep >= density:
					continue
				var scale := rng.randf_range(region.min_scale, region.max_scale) * hex_size
				var turn := rng.randf() * TAU if region.random_turn else 0.0
				var shade := 1.0 + rng.randf_range(-region.color_variation, region.color_variation)
				var kind_roll := rng.randf()
				var tint_roll := rng.randi()
				var ground := grid.surface_y(point, level)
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


func _thickness(hex: Vector2i, id: int, painted: Dictionary[Vector2i, int],
		shares: Dictionary[Vector3i, float]) -> PackedFloat32Array:
	var middle := _share_round(hex, id, painted, shares)
	var sides := PackedFloat32Array()
	var least := middle
	for direction in HexGrid.DIRECTIONS:
		sides.append(_share_round(hex + direction, id, painted, shares))
		least = minf(least, sides[-1])
	if least >= 1.0:
		return PackedFloat32Array()
	var thickness := PackedFloat32Array([middle])
	for k in 6:
		thickness.append((middle + sides[(k + 5) % 6] + sides[k]) / 3.0)
	return thickness


func _share_round(hex: Vector2i, id: int, painted: Dictionary[Vector2i, int],
		shares: Dictionary[Vector3i, float]) -> float:
	var key := Vector3i(hex.x, hex.y, id)
	if shares.has(key):
		return shares[key]
	var land := 0.0
	var same := 0.0
	for i in ROUND.size():
		var other := hex + ROUND[i]
		var there: int = painted.get(other, -2)
		if there == -2:
			there = _scenery_region_id(other) if not grid.is_water(other) else -1
			painted[other] = there
		if there == -1:
			continue
		var weight := 1.0 if i < 7 else 0.5
		land += weight
		if there == id:
			same += weight
	shares[key] = same / land if land > 0.0 else 1.0
	return shares[key]


func _thickness_at(point: Vector2, thickness: PackedFloat32Array) -> float:
	var k := posmod(floori(point.angle() / (PI / 3.0)), 6)
	var a := Vector2.from_angle(k * PI / 3.0) * hex_size
	var b := Vector2.from_angle((k + 1) * PI / 3.0) * hex_size
	var along_a := point.cross(b) / a.cross(b)
	var along_b := a.cross(point) / a.cross(b)
	var share := thickness[0] * (1.0 - along_a - along_b) + thickness[k + 1] * along_a \
			+ thickness[(k + 1) % 6 + 1] * along_b
	return maxf(smoothstep(EDGE_THINNEST, 1.0, share), EDGE_LEAST)


func _scenery_kind_at(hex: Vector2i, region_id: int) -> int:
	var feature := _feature_id(hex)
	if feature > 0:
		return regions.size() + 1 + feature
	if _farm_cells.has(hex):
		return regions.size() + 1
	return region_id - 1 if region_id > 0 else regions.size()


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


func _place_town(hex: Vector2i, kind: int, level: int, placed: Array) -> void:
	var rng := RandomNumberGenerator.new()
	for item: TownPlan.Item in _town_items.get(hex, []):
		rng.seed = hash(item.point)
		_place_item(placed, _scenery_kinds[kind], item.model, hex, item.point, level, item.scale, item.turn, rng)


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
			if rng.randf() < 0.15:
				continue
			_place_item(placed, scenery, _model_at(scenery, rng.randf()), hex, point, level,
					rng.randf_range(definition.min_scale, definition.max_scale) * hex_size,
					rng.randf() * TAU, rng)


static func _model_at(scenery: SceneryKind, share: float) -> int:
	var left := share * scenery.total_weight
	for m in scenery.models.size():
		left -= scenery.models[m].weight
		if left < 0.0:
			return m
	return maxi(scenery.models.size() - 1, 0)
