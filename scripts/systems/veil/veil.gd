@abstract
class_name Veil
extends Node3D

const GROUP := &"veils"
const CHECK_SECONDS := 0.1

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var landmark_system: LandmarkSystem

@export_category("Clears")
## How many hexes round it each keeps clear. 0: only its own, -1: none.
@export_range(-1, 12) var road_clears: int = 0
@export_range(0, 12) var tower_clears: int = 2
@export_range(0, 12) var camp_clears: int = 3
@export_range(0, 12) var town_clears: int = 3

@export_category("Look")
## Drawn over hidden hexes on the strategy map.
@export var map_material: ShaderMaterial

var is_on := false
var hidden: Dictionary[Vector2i, bool] = {}
var beacon_clears := 0
var has_beacon := false

var _clearers: Dictionary[Vector2i, int] = {}
var _covered: Array[Vector2i] = []
var _cover: HexCover
var _check_in := 0.0


func _ready() -> void:
	process_physics_priority = 10
	if not is_on:
		set_process(false)
		set_physics_process(false)
		return
	add_to_group(GROUP)
	global_transform = map.global_transform
	_covered = _find_covered()
	_cover = HexCover.new(map.board_cells())
	_make_map_layer()
	_make_look()
	_look_round.call_deferred(true)


func _exit_tree() -> void:
	Enemy.veiled = {}


func has_landed() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func covered_hexes() -> Array[Vector2i]:
	return _covered


@abstract func _find_covered() -> Array[Vector2i]


@abstract func _make_look() -> void


@abstract func _materials() -> Array[ShaderMaterial]


func _physics_process(delta: float) -> void:
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look_round()
	for enemy in Enemy.all():
		enemy.visible = not enemy.is_hidden()


func _look_round(at_once := false) -> void:
	var clearers := _find_clearers()
	if not _has_changed(clearers) and not at_once:
		return
	var added := clearers.keys().filter(func(hex: Vector2i) -> bool: return not _clearers.has(hex))
	var landed := not at_once and _clearers.is_empty()
	_clearers = clearers
	if landed:
		_land()
	else:
		_cover_again(6, added)
	if at_once:
		_cover.finish()


func _has_changed(clearers: Dictionary[Vector2i, int]) -> bool:
	return clearers != _clearers


func _land() -> void:
	_cover_again(6, _clearers.keys())


func _cover_again(most_steps: int, middles: Array = []) -> void:
	hidden = _find_hidden()
	Enemy.veiled = hidden
	_cover.set_covered(hidden, func(hex: Vector2i) -> int:
		return middles.reduce(func(least: int, from: Vector2i) -> int:
			return mini(least, HexGrid.distance(hex, from)), most_steps))


func _find_hidden() -> Dictionary[Vector2i, bool]:
	var found: Dictionary[Vector2i, bool] = {}
	for hex in _covered:
		found[hex] = true
	_clear(found, _clearers)
	return found


func _find_clearers() -> Dictionary[Vector2i, int]:
	var found: Dictionary[Vector2i, int] = {}
	if not has_landed():
		return found
	var road := road_builder.network
	if road_clears >= 0:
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


static func _clear(from: Dictionary[Vector2i, bool], clearers: Dictionary[Vector2i, int]) -> void:
	for hex in clearers:
		for other in HexGrid.within(hex, clearers[hex]):
			from.erase(other)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var blend := camera.map_blend if camera != null else 0.0
	for material: ShaderMaterial in _materials() + ([map_material] as Array[ShaderMaterial]):
		material.set_shader_parameter(&"map_blend", blend)
	_cover.advance(GameSpeed.real_seconds(delta))


func _make_map_layer() -> void:
	_cover.apply(map_material, map.grid)
	var on_map := MeshInstance3D.new()
	on_map.mesh = HexSheet.build(map.grid, _covered, 1)
	on_map.material_override = map_material
	on_map.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on_map.layers = ZoomScale.MAP_LAYER
	add_child(on_map)
