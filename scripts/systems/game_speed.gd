class_name GameSpeed
extends Node


## The speeds to choose from.
@export var speeds: Array[float] = [1.0, 2.0, 5.0]

static var _chosen := 0

var _buttons: Array[Button] = []


func _ready() -> void:
	_build_ui()
	choose(mini(_chosen, speeds.size() - 1))


func _exit_tree() -> void:
	_apply(1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"next_game_speed"):
		choose((_chosen + 1) % speeds.size())
		get_viewport().set_input_as_handled()


func choose(index: int) -> void:
	_chosen = index
	_buttons[index].set_pressed_no_signal(true)
	_apply(speeds[index])


func current() -> float:
	return speeds[_chosen]


static func real_seconds(delta: float) -> float:
	return delta / maxf(Engine.time_scale, 0.001)


func _apply(speed: float) -> void:
	var ticks: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	var most_steps: int = ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")
	Engine.time_scale = speed
	Engine.physics_ticks_per_second = roundi(ticks * speed)
	Engine.max_physics_steps_per_frame = maxi(most_steps, ceili(speed * 2.0))


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "GameSpeedUI"
	add_child(layer)
	var row := Ui.row(layer)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var group := ButtonGroup.new()
	for index in speeds.size():
		var button := Ui.button(row, "%sx" % str(speeds[index]).trim_suffix(".0"), choose.bind(index))
		button.tooltip_text = "Game speed (F for the next)"
		button.toggle_mode = true
		button.button_group = group
		_buttons.append(button)
