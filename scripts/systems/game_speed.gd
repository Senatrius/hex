class_name GameSpeed
extends Node
## Lets the player run the game faster, with buttons or a key.
##
## Everything that decides a game (enemies, towers, shots) moves in
## _physics_process(), in steps of a fixed length. Faster means more steps per
## second, never longer ones, so a game goes the same way at any speed and
## nothing skips past anything. Only looks and the camera use _process().
##
## If the computer can't keep up, the game runs slower than asked instead of
## getting less exact.

const NEXT_ACTION := &"next_game_speed"

## The speeds to choose from.
@export var speeds: Array[float] = [1.0, 2.0, 5.0]

## The one in use, kept when the island starts over.
static var _chosen := 0

var _buttons: Array[Button] = []


func _ready() -> void:
	if not InputMap.has_action(NEXT_ACTION):
		InputMap.add_action(NEXT_ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_F
		InputMap.action_add_event(NEXT_ACTION, key)
	_build_ui()
	choose(mini(_chosen, speeds.size() - 1))


func _exit_tree() -> void:
	_apply(1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(NEXT_ACTION):
		choose((_chosen + 1) % speeds.size())
		get_viewport().set_input_as_handled()


## Runs the game at speeds[index].
func choose(index: int) -> void:
	_chosen = index
	_buttons[index].set_pressed_no_signal(true)
	_apply(speeds[index])


func current() -> float:
	return speeds[_chosen]


## `delta` from _process() as time on the clock, for what shouldn't speed up.
static func real_seconds(delta: float) -> float:
	return delta / maxf(Engine.time_scale, 0.001)


func _apply(speed: float) -> void:
	var ticks: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	var most_steps: int = ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = roundi(ticks * speed)
	# Enough steps to keep the speed up at half the usual frame rate.
	Engine.max_physics_steps_per_frame = maxi(most_steps, ceili(speed * 2.0))


## Placeholder UI: a button per speed, bottom left.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GameSpeedUI"
	add_child(layer)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(row)
	var group := ButtonGroup.new()
	for index in speeds.size():
		var button := Button.new()
		button.text = "%sx" % str(speeds[index]).trim_suffix(".0")
		button.tooltip_text = "Game speed (F for the next)"
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(choose.bind(index))
		row.add_child(button)
		_buttons.append(button)
