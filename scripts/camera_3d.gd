class_name RtsCamera
extends Camera3D

const MAP_PITCH := deg_to_rad(89.5)

signal map_blend_changed(blend: float)

## Keeps the focus over the map and on top of the terrain. Without one the
## camera still works, over a flat ground at height 0.
@export var map: MapGenerator


@export_group("Pan")
## How fast keys pan, in zoom distances per second, so it
## feels the same zoomed in and out.
@export var pan_speed: float = 1.0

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

@export_group("Strategy map")
@export var strategy_map: bool = true
## Closest the strategy map zooms in; closer goes back to the board. The
## furthest shows the whole map.
@export var map_min_distance: float = 210.0
## Room around the whole map when fully zoomed out, so buttons don't cover its
## edges.
@export_range(1.0, 2.0, 0.01) var map_margin: float = 1.22
## Seconds the switch takes.
@export_range(0.05, 3.0, 0.05) var map_transition: float = 0.8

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

var focus := Vector3.ZERO
var yaw := 0.0
var pitch := deg_to_rad(50.0)
var distance := 20.0

var map_view := false
var map_blend := 0.0

var _board_distance := 0.0
var _board_focus := Vector3.ZERO
var _map_focus := Vector3.ZERO
var _target_focus := Vector3.ZERO
var _target_yaw := 0.0
var _target_pitch := 0.0
var _target_distance := 0.0
var _grab_point := Vector3.ZERO
var _grab_height := 0.0
var _grabbing := false
var _bounds := Rect2()
var _bounds_grid: HexGrid


func _exit_tree() -> void:
	ZoomScale.map_blend = 0.0


func _ready() -> void:
	_start_from_current_view()
	if _grid() != null:
		if map.camp_spots.is_empty():
			go_over_island()
		else:
			go_over_camp_spots()


func _start_from_current_view() -> void:
	var forward := -global_basis.z
	pitch = clampf(asin(clampf(-forward.y, -1.0, 1.0)),
			deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	yaw = atan2(-forward.x, -forward.z)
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


func go_over_island() -> void:
	var grid := _grid()
	var middle := Vector3.ZERO
	var count := 0
	for hex in grid.heights:
		if grid.get_height(hex) > 0:
			middle += grid.axial_to_world(hex)
			count += 1
	if count > 0:
		middle /= count
	else:
		_clamp_to_map(focus)
		middle = Vector3(_bounds.get_center().x, 0.0, _bounds.get_center().y)
	_go_over(middle)


func go_over_camp_spots() -> void:
	var grid := _grid()
	var middle := Vector3.ZERO
	for hex in map.camp_spots:
		middle += grid.axial_to_world(hex) / map.camp_spots.size()
	var nearest := grid.axial_to_world(map.camp_spots[0])
	for hex in map.camp_spots:
		var spot := grid.axial_to_world(hex)
		if _flat_distance(spot, middle) < _flat_distance(nearest, middle):
			nearest = spot
	_go_over(nearest)


func _go_over(point: Vector3) -> void:
	focus = _clamp_to_map(map.global_transform * point)
	focus.y = _ground_height(focus)
	distance = max_distance
	_target_focus = focus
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


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"strategy_map") and strategy_map:
		toggle_map()
		get_viewport().set_input_as_handled()


func glide_to(point: Vector3) -> void:
	if not map_view:
		_target_focus = _clamp_to_map(point)


func toggle_map() -> void:
	if map_view:
		var moved := _flat_distance(_target_focus, _map_focus) > 1.0
		_close_map(_board_distance)
		if not moved:
			_target_focus = _board_focus
		return
	_open_map()
	_target_distance = _whole_map_distance()
	if _grid() != null:
		_target_focus = _clamp_to_map(map.global_transform
				* Vector3(_bounds.get_center().x, 0.0, _bounds.get_center().y))
	_map_focus = _target_focus


func _open_map() -> void:
	map_view = true
	_board_distance = _target_distance
	_board_focus = _target_focus
	_map_focus = Vector3.INF


func _close_map(to_distance: float) -> void:
	map_view = false
	_target_distance = clampf(to_distance, min_distance, max_distance)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _whole_map_distance() -> float:
	if _grid() == null:
		return map_min_distance * 2.0
	_clamp_to_map(focus)
	var size := _bounds.size + Vector2.ONE * _grid().hex_size * 3.0
	var wide := absf(size.x * cos(_target_yaw)) + absf(size.y * sin(_target_yaw))
	var high := absf(size.x * sin(_target_yaw)) + absf(size.y * cos(_target_yaw))
	var view := get_viewport().get_visible_rect().size
	var half_height := tan(deg_to_rad(fov) * 0.5)
	var fit := maxf(high * 0.5 / half_height,
			wide * 0.5 / (half_height * view.x / maxf(view.y, 1.0)))
	return maxf(fit * map_margin, map_min_distance * 1.1)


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
			_grabbing = false
			if button.pressed:
				_grab_height = focus.y
				var point: Variant = _ground_point(button.position, _grab_height)
				if point != null:
					_grab_point = point
					_grabbing = true


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	var move := Input.get_vector(&"camera_left", &"camera_right", &"camera_forward", &"camera_back")
	if move != Vector2.ZERO:
		var right := Vector3(cos(_target_yaw), 0.0, -sin(_target_yaw))
		var back := Vector3(sin(_target_yaw), 0.0, cos(_target_yaw))
		_target_focus += (right * move.x + back * move.y) * pan_speed * _target_distance * delta
	_target_yaw += deg_to_rad(key_rotate_speed) * delta \
			* Input.get_axis(&"camera_rotate_left", &"camera_rotate_right")
	_target_focus = _clamp_to_map(_target_focus)

	var blend := move_toward(map_blend, 1.0 if map_view else 0.0, delta / map_transition)
	var switching := blend != map_blend
	if switching:
		map_blend = blend
		ZoomScale.map_blend = blend

	var weight := 1.0 - exp(-(2.8 / map_transition if switching else smoothing) * delta)
	focus.x = lerpf(focus.x, _target_focus.x, weight)
	focus.z = lerpf(focus.z, _target_focus.z, weight)
	focus.y = lerpf(focus.y, _ground_height(focus), 1.0 - exp(-height_smoothing * delta))
	yaw = lerp_angle(yaw, _target_yaw, weight)
	pitch = lerpf(pitch, _target_pitch, weight)
	distance = lerpf(distance, _target_distance, weight)
	_apply()
	if switching:
		map_blend_changed.emit(map_blend)


func _drag_to(screen_position: Vector2) -> void:
	var point: Variant = _ground_point(screen_position, _grab_height)
	if point == null:
		return
	var shift: Vector3 = _grab_point - point
	shift.y = 0.0
	var moved := _clamp_to_map(focus + shift)
	_target_focus += moved - focus
	focus = moved
	_apply()


func _zoom(factor: float) -> void:
	if map_view:
		if factor < 1.0 and _target_distance <= map_min_distance * 1.001:
			_close_map(max_distance)
		else:
			_target_distance = clampf(_target_distance * factor, map_min_distance,
					_whole_map_distance())
		return
	if strategy_map and factor > 1.0 and _target_distance >= max_distance * 0.999:
		_open_map()
		_target_distance = minf(map_min_distance * 1.25, _whole_map_distance())
		return
	_target_distance = clampf(_target_distance * factor, min_distance, max_distance)


func _apply() -> void:
	var down := lerpf(pitch, MAP_PITCH, smoothstep(0.0, 1.0, map_blend))
	var offset := Vector3(sin(yaw) * cos(down), sin(down), cos(yaw) * cos(down))
	global_position = focus + offset * distance
	near = maxf(distance * near_share, 0.05)
	var grid := _grid()
	ZoomScale.view_distance = distance / (grid.hex_size if grid != null else 1.0)
	look_at(focus, Vector3.UP)


func _ground_point(screen_position: Vector2, height: float) -> Variant:
	var plane := Plane(Vector3.UP, height)
	return plane.intersects_ray(project_ray_origin(screen_position),
			project_ray_normal(screen_position))


func _ground_height(position: Vector3) -> float:
	var grid := _grid()
	if grid == null:
		return 0.0
	var local := map.global_transform.affine_inverse() * position
	var level := maxi(grid.get_height(grid.world_to_axial(local)), 0)
	local.y = grid.surface_y(Vector2(local.x, local.z), level)
	return (map.global_transform * local).y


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


func save_state() -> Dictionary:
	return {
		"focus": _board_focus if map_view else _target_focus,
		"yaw": _target_yaw,
		"pitch": _target_pitch,
		"distance": _board_distance if map_view else _target_distance,
	}


func load_state(state: Dictionary) -> void:
	_target_focus = _clamp_to_map(state["focus"])
	_target_yaw = state["yaw"]
	_target_pitch = state["pitch"]
	_target_distance = state["distance"]
	focus = _target_focus
	focus.y = _ground_height(focus)
	yaw = _target_yaw
	pitch = _target_pitch
	distance = _target_distance
	_apply()
