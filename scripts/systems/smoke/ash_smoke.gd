class_name AshSmoke
extends Node3D

const GROUP := &"ash_smoke"

const TOP_LEVEL := 6
const CHECK_SECONDS := 0.1
const TALLEST := 3.0
const EDGE_CROWDING := 1.7

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var landmark_system: LandmarkSystem

@export_category("Clears")
## How many hexes round it each keeps clear. 0: only its own.
@export_range(0, 12) var road_clears: int = 0
@export_range(0, 12) var tower_clears: int = 2
@export_range(0, 12) var camp_clears: int = 3
@export_range(0, 12) var town_clears: int = 3
## What towers, the camp and captured settlements clear of an ash cloud. Road
## clears none of it.
@export_range(0, 12) var cloud_clears: int = 1

@export_category("Look")
@export var layer_materials: Array[ShaderMaterial] = []
@export var map_material: ShaderMaterial
## Stands on the crater: the highest lava on the map.
@export var plume_scene: PackedScene
## Triangles along a hex's edge, near and far, and where far begins (hexes).
@export var near_cuts: int = 5
@export var far_cuts: int = 3
@export var far_from: float = 26.0

var is_on := false
var hidden: Dictionary[Vector2i, bool] = {}
var beacon_clears := 0
var has_beacon := false

var _clearers: Dictionary[Vector2i, int] = {}
var _cloud: Dictionary[Vector2i, bool] = {}
var _cloud_clearers: Dictionary[Vector2i, int] = {}
var _low: Array[Vector2i] = []
var _cover: HexCover
var _crater := HexGrid.NO_HEX
var _check_in := 0.0
var _plume: VolcanoPlume


func _ready() -> void:
	process_physics_priority = 10
	add_to_group(GROUP)
	if not is_on:
		set_process(false)
		set_physics_process(false)
		return
	_low = _find_low_hexes()
	_cover = HexCover.new(map.board_cells())
	_make_layers()
	_raise_plume()
	_look_round.call_deferred(true)


func _exit_tree() -> void:
	Enemy.smoke = {}


func has_landed() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func low_hexes() -> Array[Vector2i]:
	return _low


func set_cloud(hexes: Dictionary[Vector2i, bool]) -> void:
	if hexes != _cloud:
		_cloud = hexes
		_cover_again(0)


func erupt() -> void:
	get_tree().call_group(Weather.GROUP, &"gust", 6.0)
	if _plume != null:
		_plume.erupt()


func _physics_process(delta: float) -> void:
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look_round()
	for enemy in Enemy.all():
		enemy.visible = not enemy.is_hidden()


func _look_round(at_once := false) -> void:
	var clearers := _find_clearers()
	var cloud_clearers := _find_cloud_clearers(clearers)
	if clearers == _clearers and cloud_clearers == _cloud_clearers and not at_once:
		return
	var landed := not at_once and _clearers.is_empty()
	var added := clearers.keys().filter(func(hex: Vector2i) -> bool: return not _clearers.has(hex))
	_clearers = clearers
	_cloud_clearers = cloud_clearers
	if landed:
		erupt()
		added = [_crater]
	_cover_again(1000 if landed else 6, added)
	if at_once:
		_cover.finish()


func _cover_again(most_steps: int, middles: Array = []) -> void:
	hidden = _find_smoke()
	Enemy.smoke = hidden
	_cover.set_covered(hidden, func(hex: Vector2i) -> int:
		return middles.reduce(func(least: int, from: Vector2i) -> int:
			return mini(least, HexGrid.distance(hex, from)), most_steps))


func _find_clearers() -> Dictionary[Vector2i, int]:
	var found: Dictionary[Vector2i, int] = {}
	if not has_landed():
		return found
	var road := road_builder.network
	for cell in road.nodes():
		found[cell.hex] = road_clears
	for index: int in road.connected_sites():
		for hex in road.sites[index].cells:
			found[hex] = town_clears if road.captured.has(index) else 0
	for hex in landmark_system.landmarks:
		var landmark: Landmark = landmark_system.landmarks[hex]
		if landmark.awake:
			found[hex] = landmark.sight
	for hex in tower_builder.occupied:
		found[hex] = tower_clears + beacon_clears
	found[road.camp] = camp_clears
	return found


func _find_cloud_clearers(clearers: Dictionary[Vector2i, int]) -> Dictionary[Vector2i, int]:
	var found: Dictionary[Vector2i, int] = {}
	if clearers.is_empty():
		return found
	var road := road_builder.network
	for index: int in road.captured:
		for hex in road.sites[index].cells:
			found[hex] = cloud_clears
	for hex in tower_builder.occupied:
		found[hex] = clearers[hex] if has_beacon else cloud_clears
	for hex in landmark_system.landmarks:
		if clearers.has(hex) and landmark_system.landmarks[hex].sight > 0:
			found[hex] = clearers[hex]
	found[road.camp] = cloud_clears
	return found


func _find_low_hexes() -> Array[Vector2i]:
	var low: Array[Vector2i] = []
	for hex: Vector2i in map.grid.heights:
		var level := map.grid.get_height(hex)
		if level <= TOP_LEVEL and (level > 0 or HexGrid.DIRECTIONS.any(
				func(direction: Vector2i) -> bool: return map.grid.get_height(hex + direction) > 0)):
			low.append(hex)
	return low


func _find_smoke() -> Dictionary[Vector2i, bool]:
	var smoke: Dictionary[Vector2i, bool] = {}
	if not has_landed():
		return smoke
	for hex in _low:
		smoke[hex] = true
	_clear(smoke, _clearers)
	if not _cloud.is_empty():
		var cloud := _cloud.duplicate()
		_clear(cloud, _cloud_clearers)
		smoke.merge(cloud)
	return smoke


static func _clear(smoke: Dictionary[Vector2i, bool], clearers: Dictionary[Vector2i, int]) -> void:
	for hex in clearers:
		for other in HexGrid.within(hex, clearers[hex]):
			smoke.erase(other)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var blend := camera.map_blend if camera != null else 0.0
	for material: ShaderMaterial in layer_materials + ([map_material] as Array[ShaderMaterial]):
		material.set_shader_parameter(&"map_blend", blend)
	_cover.advance(GameSpeed.real_seconds(delta))


func _make_layers() -> void:
	var grid := map.grid
	global_transform = map.global_transform
	for material in layer_materials:
		_cover.apply(material, grid)
		material.set_shader_parameter(&"level_height", grid.height_step)
		material.set_shader_parameter(&"sea_height", maxf(grid.water_y, 0.0))
		HexSheet.lay(self, grid, _low, material, TALLEST * grid.hex_size,
				near_cuts, far_cuts, far_from, EDGE_CROWDING)
	_cover.apply(map_material, grid)
	var on_map := MeshInstance3D.new()
	on_map.mesh = HexSheet.build(grid, _low, 1)
	on_map.material_override = map_material
	on_map.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on_map.layers = ZoomScale.MAP_LAYER
	add_child(on_map)


func _raise_plume() -> void:
	var most := 0
	for region in map.map_regions:
		if region.definition.ground != HexFeature.Ground.LAVA:
			continue
		for hex in region.cells:
			var level := map.grid.get_height(hex) * 10
			for direction in HexGrid.DIRECTIONS:
				level += 1 if map.region_cells.get(hex + direction, -1) == region.index else 0
			if level > most:
				most = level
				_crater = hex
	if _crater == HexGrid.NO_HEX or plume_scene == null:
		return
	_plume = plume_scene.instantiate()
	_plume.position = map.grid.axial_to_world(_crater) \
			+ Vector3.UP * map.grid.level_to_y(map.grid.get_height(_crater))
	add_child(_plume)
