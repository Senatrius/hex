class_name IslandEvents
extends Node

@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
@export var reward_system: RewardSystem
@export var smoke: AshSmoke

var event_scene: PackedScene
var event: IslandEvent


func _ready() -> void:
	if event_scene == null:
		return
	event = event_scene.instantiate()
	event.events = self
	add_child(event)
	wave_spawner.wave_started.connect(func(_wave: int) -> void: _follow())
	wave_spawner.wave_finished.connect(_on_wave_finished)
	_follow.call_deferred(true)


func is_coming() -> bool:
	return event != null and not event.is_on and not wave_spawner.running \
			and event.covers(wave_spawner.wave + 1)


func _follow(at_once := false) -> void:
	var wave := wave_spawner.wave
	var wanted := event.covers(wave) and (wave_spawner.running or event.waves_left(wave) > 1)
	if wanted and not event.is_on:
		event.start(at_once)
	elif event.is_on and not wanted:
		event.stop()


func _on_wave_finished(wave: int) -> void:
	_follow()
	if event.next_start(wave + 1) == wave + 2:
		wave_spawner.add_message.call_deferred(event.warning)
