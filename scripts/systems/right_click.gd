class_name RightClick
extends RefCounted
## Tells right clicks from right drags (which move the camera): the button has
## to come up close to where it went down.

## How far, in pixels, the mouse may move in between.
const SLOP := 6.0

var _pressed_at := Vector2.INF


## Feed it every input event: whether `event` ends a right click.
func ended_by(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if click.pressed:
		_pressed_at = click.position
		return false
	return click.position.distance_to(_pressed_at) <= SLOP
