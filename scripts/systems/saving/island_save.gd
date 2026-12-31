class_name IslandSave
extends Node

const VERSION := 1

@export var run: IslandRun
@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var wave_spawner: WaveSpawner
@export var systems: Array[Node] = []

var _before_wave: Dictionary = {}


func _ready() -> void:
	wave_spawner.wave_starting.connect(func() -> void: _before_wave = _gather())
	wave_spawner.wave_finished.connect(func(_wave: int) -> void: _on_wave_finished.call_deferred())
	wave_spawner.camp_destroyed.connect(erase)
	_load()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


func save() -> Error:
	if run.over or not has_started():
		return OK
	var error := SaveFile.write(_path(), _before_wave if wave_spawner.running else _gather())
	if error != OK:
		push_error("The game couldn't be saved: %s" % error_string(error))
	return error


func leave() -> Error:
	var error := save()
	if error == OK:
		IslandScene.leave(get_tree())
	return error


static func saved_wave(island: Island) -> int:
	var data := SaveFile.read(_path_of(island))
	if not _fits(data, island.map_data):
		return -1
	return data["systems"]["WaveSpawner"]["wave"]


static func saved_difficulty(island: Island) -> StringName:
	var data := SaveFile.read(_path_of(island))
	if not _fits(data, island.map_data):
		return &""
	return data.get("difficulty", GameBalance.NORMAL)


static func saved_origin(island_id: StringName) -> Dictionary:
	return SaveFile.read(_path_for(island_id)).get("origin", {})


static func erase_of(island: Island) -> void:
	SaveFile.erase(_path_of(island))


func has_started() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func erase() -> void:
	_before_wave = {}
	SaveFile.erase(_path())


func start_over() -> void:
	erase()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _path() -> String:
	return _path_of(run.island)


static func _path_of(island: Island) -> String:
	return _path_for(island.id)


static func _path_for(island_id: StringName) -> String:
	return "user://islands/%s.save" % island_id


func _on_wave_finished() -> void:
	_before_wave = {}
	save()


func _gather() -> Dictionary:
	var states := {}
	for system in systems:
		states[system.name] = system.save_state()
	return {"version": VERSION, "map": _fingerprint(map.map_data), "origin": run.island.origin(),
			"difficulty": run.difficulty.id, "systems": states}


func _load() -> void:
	var data := SaveFile.read(_path())
	if data.is_empty():
		return
	if not _fits(data, map.map_data):
		wave_spawner.add_message("The island has changed since your last game, so it starts over.")
		return
	var states: Dictionary = data["systems"]
	for system in systems:
		if states.has(system.name):
			system.load_state(states[system.name])
	road_builder.refresh()


static func _fingerprint(map_data: HexMapData) -> int:
	return map_data.fingerprint() if map_data != null else 0


static func _fits(data: Dictionary, map_data: HexMapData) -> bool:
	return data.get("version") == VERSION and data.get("map") == _fingerprint(map_data) \
			and _has_all_resources(data)


static func _has_all_resources(value: Variant) -> bool:
	if value is Dictionary:
		return _has_all_resources(value.keys()) and _has_all_resources(value.values())
	if value is Array or value is PackedStringArray:
		for part: Variant in value:
			if not _has_all_resources(part):
				return false
		return true
	return not (value is String and value.begins_with("res://")) or ResourceLoader.exists(value)
