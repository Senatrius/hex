@tool
extends EditorPlugin
## Paints a MapGenerator's map data in the 3D viewport. Select the Map node and
## press Paint in the panel on the right of the 3D editor: the terrain is
## swapped for a quick preview of plain hex columns that follows the brush, and
## Build terrain turns the result into the real terrain. Each stroke is one
## undo step, and the map data file is saved with the scene.

const PainterPanel := preload("painter_panel.gd")
const HexMapPreview := preload("hex_map_preview.gd")

var _panel: PainterPanel
var _map: MapGenerator
## The map data being watched for changes, to know when it needs saving.
var _data: HexMapData
var _data_dirty := false
## While painting: the preview and an unwarped grid of the data to pick on.
var _preview: HexMapPreview
var _grid: HexGrid
## During a stroke: each touched cell's level before the stroke, by index.
var _stroke: Dictionary = {}
var _stroking := false


func _enter_tree() -> void:
	_panel = PainterPanel.new()
	_panel.paint_mode_toggled.connect(_set_painting)
	_panel.build_requested.connect(_build_terrain)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_SIDE_RIGHT, _panel)
	_panel.hide()


func _exit_tree() -> void:
	_set_painting(false)
	_watch(null)
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_SIDE_RIGHT, _panel)
	_panel.queue_free()


func _handles(object: Object) -> bool:
	return object is MapGenerator


func _edit(object: Object) -> void:
	var map := object as MapGenerator
	if map == _map:
		return
	_set_painting(false)
	_map = map
	_watch(map.map_data if map != null else null)
	_panel.set_map(map)


func _make_visible(visible: bool) -> void:
	_panel.visible = visible
	if visible and _map != null:
		_panel.set_map(_map)
	else:
		_set_painting(false)


func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if _preview == null:
		return AFTER_GUI_INPUT_PASS

	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_BRACKETLEFT or key.keycode == KEY_BRACKETRIGHT:
			_panel.brush_size += 1 if key.keycode == KEY_BRACKETRIGHT else -1
			return AFTER_GUI_INPUT_STOP
		return AFTER_GUI_INPUT_PASS

	var motion := event as InputEventMouseMotion
	if motion != null:
		var hex := _pick(camera, motion.position)
		if _stroking and hex != HexGrid.NO_HEX:
			_paint(hex)
		_preview.show_brush(_brush_cells(hex))
		return AFTER_GUI_INPUT_STOP if _stroking else AFTER_GUI_INPUT_PASS

	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return AFTER_GUI_INPUT_PASS
	if button.pressed:
		var hex := _pick(camera, button.position)
		if hex == HexGrid.NO_HEX:
			return AFTER_GUI_INPUT_STOP
		if button.ctrl_pressed:
			_panel.level = maxi(_grid.get_height(hex), 0)
		else:
			_stroking = true
			_stroke.clear()
			_paint(hex)
			_preview.show_brush(_brush_cells(hex))
	elif _stroking:
		_end_stroke()
	return AFTER_GUI_INPUT_STOP


func _save_external_data() -> void:
	# Embedded map data is saved inside the scene; a file needs saving here.
	if _data_dirty and _data != null and _data.resource_path.is_absolute_path() \
			and not _data.resource_path.contains("::"):
		ResourceSaver.save(_data)
	_data_dirty = false


func _get_unsaved_status(for_scene: String) -> String:
	if for_scene.is_empty() and _data_dirty:
		return "Save changes to the painted map data before closing?"
	return ""


func _set_painting(on: bool) -> void:
	if _stroking:
		_end_stroke()
	if on and _map != null and _map.map_data == null:
		_panel.show_status("Assign map_data, or use Import heightmap into map data, to paint.")
	on = on and _map != null and _map.map_data != null
	if on:
		_panel.show_status("")
	_panel.set_painting(on)
	if on == (_preview != null):
		return
	if on:
		_watch(_map.map_data)
		_grid = HexGrid.from_data(_data, _map.level_count, _map.hex_size, _map.height_step)
		_preview = HexMapPreview.new()
		_preview.name = "HexMapPreview"
		# No owner, so it is never saved into the scene.
		_map.add_child(_preview)
		_preview.setup(_map, _grid)
		_map.set_terrain_visible(false)
	else:
		_preview.queue_free()
		_preview = null
		_grid = null
		if is_instance_valid(_map):
			_map.set_terrain_visible(true)


func _build_terrain() -> void:
	if _map == null:
		return
	_set_painting(false)
	_map.regenerate()


## The hex under the mouse, picked on the preview's columns. NO_HEX if none.
func _pick(camera: Camera3D, screen_position: Vector2) -> Vector2i:
	var to_map := _map.global_transform.affine_inverse()
	var origin := to_map * camera.project_ray_origin(screen_position)
	var direction := (to_map.basis * camera.project_ray_normal(screen_position)).normalized()
	var hex := _grid.pick(origin, direction)
	return hex if _grid.has_hex(hex) else HexGrid.NO_HEX


## The hexes a brush centred on `centre` covers.
func _brush_cells(centre: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if centre == HexGrid.NO_HEX:
		return cells
	var reach := _panel.brush_size - 1
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			var hex := centre + Vector2i(q, r)
			if _grid.has_hex(hex):
				cells.append(hex)
	return cells


func _paint(centre: Vector2i) -> void:
	var changes := {}
	for hex in _brush_cells(centre):
		var offset := HexGrid.axial_to_offset(hex)
		var index := _data.index_of(offset.x, offset.y)
		var current: int = _data.levels[index]
		var target := current
		match _panel.mode:
			PainterPanel.Mode.SET:
				target = _panel.level
			PainterPanel.Mode.RAISE, PainterPanel.Mode.LOWER:
				# Once per stroke, or holding still would keep going.
				if _stroke.has(index):
					continue
				var step := 1 if _panel.mode == PainterPanel.Mode.RAISE else -1
				target = clampi(current + step, 0, _map.level_count)
		if not _stroke.has(index):
			_stroke[index] = current
		changes[index] = target
	_data.set_levels(changes)


## Turns the finished stroke into one undo step.
func _end_stroke() -> void:
	_stroking = false
	var before := {}
	var after := {}
	for index: int in _stroke:
		if _data.levels[index] != _stroke[index]:
			before[index] = _stroke[index]
			after[index] = _data.levels[index]
	_stroke.clear()
	if after.is_empty():
		return
	var undo_redo := get_undo_redo()
	# The map node as context puts the step in its scene's history, which also
	# marks the scene as changed.
	undo_redo.create_action("Paint hexes", UndoRedo.MERGE_DISABLE, _map)
	undo_redo.add_do_method(_data, &"set_levels", after)
	undo_redo.add_undo_method(_data, &"set_levels", before)
	# Already painted, so not executed again now.
	undo_redo.commit_action(false)


## Follows changes to `data`, whoever makes them (brush, undo or redo).
func _watch(data: HexMapData) -> void:
	if data == _data:
		return
	if _data != null:
		_data.cells_changed.disconnect(_on_cells_changed)
	_data = data
	if _data != null:
		_data.cells_changed.connect(_on_cells_changed)


func _on_cells_changed(indices: PackedInt32Array) -> void:
	_data_dirty = true
	if _preview == null:
		return
	for index in indices:
		var hex := HexGrid.offset_to_axial(index % _data.width, index / _data.width)
		_grid.heights[hex] = mini(_data.levels[index], _map.level_count)
	_preview.update_cells(indices)
