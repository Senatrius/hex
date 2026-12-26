class_name IslandSave
extends Node
## Keeps the game on this island, so the player can leave and come back.
##
## The game is saved between waves, when nothing moves: after each wave, and
## when the player leaves. Whoever leaves in the middle of a wave comes back to
## just before it (that state is kept in memory while the wave runs). When the
## camp falls the save goes.
##
## Each of `systems` has save_state() -> Dictionary (plain values, resources by
## their path) and load_state(state). They load in the order of the list: road
## before what stands on it.
##
## Scene setup: the last node in the main scene, so everything else is ready
## when it loads.

## Add one when older saves can't be loaded any more.
const VERSION := 1

@export var run: IslandRun
@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var wave_spawner: WaveSpawner
@export var systems: Array[Node] = []

## The state before the wave that is running; empty between waves.
var _before_wave: Dictionary = {}


func _ready() -> void:
	wave_spawner.wave_starting.connect(func() -> void: _before_wave = _gather())
	# After everyone else has dealt with the end of the wave.
	wave_spawner.wave_finished.connect(func(_wave: int) -> void: _on_wave_finished.call_deferred())
	wave_spawner.camp_destroyed.connect(erase)
	_load()


func _notification(what: int) -> void:
	# The window is being closed (Alt+F4 too).
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


## Saves the game: as it is now, or as it was before the wave that is running.
func save() -> Error:
	if run.over or not has_started():
		return OK
	var error := SaveFile.write(_path(), _before_wave if wave_spawner.running else _gather())
	if error != OK:
		push_error("The game couldn't be saved: %s" % error_string(error))
	return error


## Whether there is anything to save yet.
func has_started() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func erase() -> void:
	_before_wave = {}
	SaveFile.erase(_path())


## Gives this game up and starts the island from the beginning.
func start_over() -> void:
	erase()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _path() -> String:
	return "user://islands/%s.save" % run.island.id


func _on_wave_finished() -> void:
	_before_wave = {}
	save()


func _gather() -> Dictionary:
	var states := {}
	for system in systems:
		states[system.name] = system.save_state()
	return {"version": VERSION, "map": _map_fingerprint(), "systems": states}


func _load() -> void:
	var data := SaveFile.read(_path())
	if data.is_empty():
		return
	if data.get("version") != VERSION or data.get("map") != _map_fingerprint() \
			or not _has_all_resources(data):
		wave_spawner.add_message("The island has changed since your last game, so it starts over.")
		return
	var states: Dictionary = data["systems"]
	for system in systems:
		if states.has(system.name):
			system.load_state(states[system.name])
	road_builder.refresh()


## Changes whenever the map is painted: a road and towers saved on another map
## may not fit it.
func _map_fingerprint() -> int:
	return map.map_data.fingerprint() if map.map_data != null else 0


## Whether every file the save names is still there (a road piece or building
## may have been renamed since).
static func _has_all_resources(value: Variant) -> bool:
	if value is Dictionary:
		return _has_all_resources(value.keys()) and _has_all_resources(value.values())
	if value is Array or value is PackedStringArray:
		for part: Variant in value:
			if not _has_all_resources(part):
				return false
		return true
	return not (value is String and value.begins_with("res://")) or ResourceLoader.exists(value)
