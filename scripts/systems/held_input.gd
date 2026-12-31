class_name HeldInput
extends RefCounted

const SLOP := 6.0

var _pressed_at := Vector2.INF


func ended_by(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if click.pressed:
		_pressed_at = click.position
		return false
	return click.position.distance_to(_pressed_at) <= SLOP


static func turn_from(event: InputEvent) -> int:
	if event.is_action_pressed(&"turn_held"):
		return 1
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			return 1
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			return -1
	return 0


static func key_of(action: StringName) -> String:
	var key := InputMap.action_get_events(action)[0] as InputEventKey
	return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
