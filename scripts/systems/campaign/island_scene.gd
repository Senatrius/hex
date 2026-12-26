class_name IslandScene
extends Node3D
## The scene an island is played in: sets it up for whichever island was
## chosen on the sea map, before anything else in it starts.

const PATH := "res://scenes/main.tscn"
const SEA_MAP_PATH := "res://scenes/sea_map.tscn"

## The island played last, or null: the sea map starts on it.
static var last_played: Island

## Played when the scene is run on its own from the editor.
@export var island: Island
@export var map: MapGenerator
@export var run: IslandRun
@export var wave_spawner: WaveSpawner
@export var road_builder: RoadBuilder
@export var sun: DirectionalLight3D
@export var sky: WorldEnvironment
@export var smoke: AshSmoke
@export var events: IslandEvents
@export var reward_system: RewardSystem


## Leaves the current scene for `chosen`.
static func play(tree: SceneTree, chosen: Island) -> void:
	last_played = chosen
	tree.change_scene_to_file(PATH)


## Leaves the current scene for the sea map.
static func back_to_sea(tree: SceneTree) -> void:
	tree.paused = false
	tree.change_scene_to_file(SEA_MAP_PATH)


# Parents enter the tree before their children are ready.
func _enter_tree() -> void:
	if last_played != null:
		island = last_played
	run.island = island
	island.set_up(map)
	if island.waves != null:
		wave_spawner.profile = island.waves
	smoke.is_on = island.has_smoke
	events.event_scene = island.event
	reward_system.island_buildings = island.buildings
	if island.look != null:
		_put_on(island.look)


func _put_on(look: IslandLook) -> void:
	look.light(sun, sky)
	if look.road_style != null:
		road_builder.road_style = look.road_style
	if look.weather != null:
		add_child.call_deferred(look.weather.instantiate())
