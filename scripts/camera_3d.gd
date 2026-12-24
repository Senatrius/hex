class_name RtsCamera
extends Camera3D
## An RTS camera that orbits a focus point on the ground.
##   Pan: WASD or arrow keys, right mouse drag (grabs the ground), screen edges
##        when edge_scroll is on.
##   Rotate: Q / E, or hold the middle mouse button and drag (up and down tilts).
##   Zoom: mouse wheel, or pinch on a trackpad.
## The view it starts with is whatever the camera's transform is in the scene.
## Movement eases towards its target, the same at any frame rate.

## Input actions it uses, with their default keys. Any missing from the project
## are added on start, so they can be rebound in Project Settings > Input Map.
const DEFAULT_KEYS: Dictionary[StringName, Array] = {
	&"camera_left": [KEY_A, KEY_LEFT],
	&"camera_right": [KEY_D, KEY_RIGHT],
	&"camera_forward": [KEY_W, KEY_UP],
	&"camera_back": [KEY_S, KEY_DOWN],
	&"camera_rotate_left": [KEY_Q],
	&"camera_rotate_right": [KEY_E],
}

## Keeps the focus over the map and on top of the terrain. Without one the
## camera still works, over a flat ground at height 0.
@export var map: MapGenerator

@export_group("Pan")
## How fast keys and screen edges pan, in zoom distances per second, so it
## feels the same zoomed in and out.
@export var pan_speed: float = 1.0
@export var edge_scroll: bool = false
## How close to the window edge, in pixels, the mouse must be to scroll.
@export var edge_margin: int = 12

@export_group("Rotate")
## Degrees per second for the rotate keys.
@export var key_rotate_speed: float = 90.0
## Degrees per pixel of middle mouse drag.
@export var mouse_rotate_sensitivity: float = 0.3
## Lowest and steepest angle the camera looks down at, in degrees.
@export_range(5.0, 89.0) var min_pitch: float = 25.0
@export_range(5.0, 89.0) var max_pitch: float = 80.0

@export_group("Zoom")
## Closest and furthest distance from the focus point.
@export var min_distance: float = 4.0
@export var max_distance: float = 80.0
## How much one wheel step zooms.
@export_range(1.01, 2.0) var zoom_step: float = 1.15

@export_group("Smoothing")
## How quickly movement catches up with input. Higher is snappier.
@export var smoothing: float = 12.0
## How quickly the focus follows the terrain height. Lower makes climbing a
## cliff gentler.
@export var height_smoothing: float = 4.0

@export_group("Depth")
## Nothing closer to the camera than this part of the zoom distance is drawn
## (sets `near`). The further out it starts, the better far heights are told
## apart: with a tiny fixed `near`, roads and water flicker against the ground
## when zoomed out.
@export_range(0.001, 0.2, 0.001) var near_share: float = 0.02

## The point the camera orbits and looks at, in global space.
var focus := Vector3.ZERO
## Rotation around the focus, in radians.
var yaw := 0.0
## Angle below the horizon, in radians.
var pitch := deg_to_rad(50.0)
var distance := 20.0

var _target_focus := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _target_distance := 0.0
## Ground point held by a right mouse drag, and the height of its plane.
var _grab_point := Vector3.ZERO
var _grab_height := 0.0
var _grabbing := false
## The map's hexes as a rectangle in map space (x and z), found once per grid.
var _bounds := Rect2()
var _bounds_grid: HexGrid


func _ready() -> void:
	for action: StringName in DEFAULT_KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: Key in DEFAULT_KEYS[action]:
			var key := InputEventKey.new()
			key.physical_keycode = keycode
			InputMap.action_add_event(action, key)
	_start_from_current_view()


## Works out focus, yaw, pitch and distance from the transform set in the
## scene, so the game starts with the same view the editor shows.
func _start_from_current_view() -> void:
	var forward := -global_basis.z
	pitch = clampf(asin(clampf(-forward.y, -1.0, 1.0)),
			deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	yaw = atan2(-forward.x, -forward.z)
	# Where the view meets the ground, if it does at all.
	var ground := _ground_height(global_position)
	if forward.y < -0.01:
		distance = (global_position.y - ground) / -forward.y
	focus = global_position + forward * distance
	distance = clampf(distance, min_distance, max_distance)
	focus = _clamp_to_map(focus)
	_target_focus = focus
	_target_yaw = yaw
	_target_pitch = pitch
	_target_distance = distance
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null:
		_on_mouse_button(button)
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		if motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_target_yaw -= deg_to_rad(motion.relative.x * mouse_rotate_sensitivity)
			_target_pitch = clampf(
					_target_pitch + deg_to_rad(motion.relative.y * mouse_rotate_sensitivity),
					deg_to_rad(min_pitch), deg_to_rad(max_pitch))
			get_viewport().set_input_as_handled()
		elif _grabbing and motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_drag_to(motion.position)
		return
	var magnify := event as InputEventMagnifyGesture
	if magnify != null and magnify.factor > 0.0:
		_zoom(1.0 / magnify.factor)
		get_viewport().set_input_as_handled()


func _on_mouse_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if button.pressed:
				_zoom(1.0 / zoom_step)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				_zoom(zoom_step)
				get_viewport().set_input_as_handled()
		MOUSE_BUTTON_RIGHT:
			# Not marked as handled: a right click without dragging still
			# reaches whatever uses it, such as cancelling tower placement.
			_grabbing = false
			if button.pressed:
				_grab_height = focus.y
				var point: Variant = _ground_point(button.position, _grab_height)
				if point != null:
					_grab_point = point
					_grabbing = true


func _process(delta: float) -> void:
	var move := Input.get_vector(&"camera_left", &"camera_right", &"camera_forward", &"camera_back")
	if edge_scroll:
		move = (move + _edge_direction()).limit_length(1.0)
	if move != Vector2.ZERO:
		var right := Vector3(cos(_target_yaw), 0.0, -sin(_target_yaw))
		var back := Vector3(sin(_target_yaw), 0.0, cos(_target_yaw))
		_target_focus += (right * move.x + back * move.y) * pan_speed * _target_distance * delta
	_target_yaw += deg_to_rad(key_rotate_speed) * delta \
			* Input.get_axis(&"camera_rotate_left", &"camera_rotate_right")
	_target_focus = _clamp_to_map(_target_focus)

	# Exponential easing: the same feel at any frame rate.
	var weight := 1.0 - exp(-smoothing * delta)
	focus.x = lerpf(focus.x, _target_focus.x, weight)
	focus.z = lerpf(focus.z, _target_focus.z, weight)
	focus.y = lerpf(focus.y, _ground_height(focus), 1.0 - exp(-height_smoothing * delta))
	yaw = lerp_angle(yaw, _target_yaw, weight)
	pitch = lerpf(pitch, _target_pitch, weight)
	distance = lerpf(distance, _target_distance, weight)
	_apply()


## Moves the focus so the grabbed ground point sits under `screen_position`.
func _drag_to(screen_position: Vector2) -> void:
	var point: Variant = _ground_point(screen_position, _grab_height)
	if point == null:
		return
	var shift: Vector3 = _grab_point - point
	shift.y = 0.0
	# The drag moves the camera directly, without easing, so the ground stays
	# stuck to the mouse.
	var moved := _clamp_to_map(focus + shift)
	_target_focus += moved - focus
	focus = moved
	_apply()


func _zoom(factor: float) -> void:
	_target_distance = clampf(_target_distance * factor, min_distance, max_distance)


func _apply() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	global_position = focus + offset * distance
	near = maxf(distance * near_share, 0.05)
	# Enemies, towers and markers grow as it zooms out.
	var grid := _grid()
	ZoomScale.view_distance = distance / (grid.hex_size if grid != null else 1.0)
	look_at(focus, Vector3.UP)


## Where the mouse ray meets the flat plane at `height`, or null if it misses.
func _ground_point(screen_position: Vector2, height: float) -> Variant:
	var plane := Plane(Vector3.UP, height)
	return plane.intersects_ray(project_ray_origin(screen_position),
			project_ray_normal(screen_position))


## -1 to 1 on each axis while the mouse is near a window edge.
func _edge_direction() -> Vector2:
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	var size := viewport.get_visible_rect().size
	var direction := Vector2.ZERO
	if mouse.x < edge_margin:
		direction.x = -1.0
	elif mouse.x > size.x - edge_margin:
		direction.x = 1.0
	if mouse.y < edge_margin:
		direction.y = -1.0
	elif mouse.y > size.y - edge_margin:
		direction.y = 1.0
	return direction


## The top of the terrain at a global position (water counts as level 0).
func _ground_height(position: Vector3) -> float:
	var grid := _grid()
	if grid == null:
		return 0.0
	var local := map.global_transform.affine_inverse() * position
	var level := maxi(grid.get_height(grid.hex_at(local)), 0)
	local.y = grid.surface_y(Vector2(local.x, local.z), level)
	return (map.global_transform * local).y


## Keeps a global position over the map's hexes.
func _clamp_to_map(position: Vector3) -> Vector3:
	var grid := _grid()
	if grid == null:
		return position
	if _bounds_grid != grid:
		_bounds_grid = grid
		_bounds = _map_bounds(grid)
	var local := map.global_transform.affine_inverse() * position
	local.x = clampf(local.x, _bounds.position.x, _bounds.end.x)
	local.z = clampf(local.z, _bounds.position.y, _bounds.end.y)
	return map.global_transform * local


func _grid() -> HexGrid:
	return map.grid if map != null else null


static func _map_bounds(grid: HexGrid) -> Rect2:
	var bounds := Rect2()
	var first := true
	for hex: Vector2i in grid.heights:
		var center := grid.axial_to_world(hex)
		var point := Vector2(center.x, center.z)
		if first:
			bounds = Rect2(point, Vector2.ZERO)
			first = false
		else:
			bounds = bounds.expand(point)
	return bounds
