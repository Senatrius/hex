class_name IslandEvents
extends Node
## Runs the island's event (Island.event), if it has one: tells the player when
## it comes, starts it with its wave and ends it after its last. It all follows
## from the wave's number, so there is nothing to save.

@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
@export var reward_system: RewardSystem
@export var smoke: AshSmoke

## Set by IslandScene before this is ready. None: nothing ever happens.
var event_scene: PackedScene
var event: IslandEvent

var _info: Label


func _ready() -> void:
	if event_scene == null:
		return
	event = event_scene.instantiate()
	event.events = self
	add_child(event)
	_build_ui()
	wave_spawner.wave_started.connect(func(_wave: int) -> void: _follow())
	wave_spawner.wave_finished.connect(_on_wave_finished)
	# After a saved game has loaded.
	_follow.call_deferred(true)


## Whether it comes with the next wave.
func is_coming() -> bool:
	return event != null and not event.is_on and not wave_spawner.running \
			and event.covers(wave_spawner.wave + 1)


## Has the event be there, or not, as the current wave asks for. Between two of
## its waves it stays.
func _follow(at_once := false) -> void:
	var wave := wave_spawner.wave
	var wanted := event.covers(wave) and (wave_spawner.running or event.waves_left(wave) > 1)
	if wanted and not event.is_on:
		event.start(at_once)
	elif event.is_on and not wanted:
		event.stop()
	_refresh_info()


func _on_wave_finished(wave: int) -> void:
	_follow()
	if event.next_start(wave + 1) == wave + 2:
		# After the spawner's own words on the wave.
		wave_spawner.add_message.call_deferred(event.warning)


# --- Placeholder UI: a line on the left, until there is a proper HUD ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "EventUI"
	add_child(layer)
	_info = Label.new()
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_info.offset_top -= 40.0
	_info.offset_bottom -= 40.0
	_info.mouse_filter = Control.MOUSE_FILTER_STOP
	_info.tooltip_text = event.description
	layer.add_child(_info)


func _refresh_info() -> void:
	var wave := wave_spawner.wave
	if event.is_on:
		# Between waves, the one that just ended doesn't count any more.
		var left := event.waves_left(wave) - (0 if wave_spawner.running else 1)
		_info.text = "%s: %s" % [event.display_name, "last wave" if left == 1 else "%d waves" % left]
	else:
		_info.text = "%s on wave %d" % [event.display_name, event.next_start(wave + 1)]
