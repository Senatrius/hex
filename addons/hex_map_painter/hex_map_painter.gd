@tool
extends EditorPlugin
## Paints a MapGenerator's map data in the 3D viewport. Select the Map node and
## press Paint in the panel on the right of the 3D editor. With Live terrain on,
## the real terrain is rebuilt around the brush as you paint; with it off, the
## terrain is swapped for a quick preview of plain hex columns, and is brought
## up to date when you stop painting. Each stroke is one undo step, and the map
## data file is saved with the scene. The painting itself is MapBrush, shared
## with the map builder in the game.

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
var _brush := MapBrush.new()
## Painting on the real terrain (see the panel's Live terrain).
var _live := false
## Hexes changed while the column preview hid the terrain, to update it after.
var _stale_cells: Dictionary[Vector2i, bool] = {}

func _enter_tree() -> void:
	_panel = PainterPanel.new()
	_panel.paint_mode_toggled.connect(_set_painting)
	_panel.build_requested.connect(_build_terrain)
	_panel.live_toggled.connect(func(_on: bool) -> void:
		# Start paint mode over in the other kind.
		if _preview != null:
			_set_painting(false)
			_set_painting(true))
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
		_set_brush()
		_brush.move_to(hex)
		_preview.show_brush(_brush.cells(hex))
		return AFTER_GUI_INPUT_STOP if _brush.is_painting() else AFTER_GUI_INPUT_PASS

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
			_set_brush()
			_brush.begin(hex)
			_preview.show_brush(_brush.cells(hex))
	else:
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
		_brush.use(_data, _map.level_count)
		_live = _panel.live
		_grid = HexGrid.from_data(_data, _map.level_count, _map.hex_size, _map.height_step)
		_preview = HexMapPreview.new()
		_preview.name = "HexMapPreview"
		# No owner, so it is never saved into the scene.
		_map.add_child(_preview)
		_preview.setup(_map, _grid, not _live)
		if _map.grid == null:
			_map.regenerate()
		_map.set_terrain_visible(_live)
	else:
		_preview.queue_free()
		_preview = null
		_grid = null
		if is_instance_valid(_map):
			_map.set_terrain_visible(true)
			_flush_stale_cells()


func _build_terrain() -> void:
	if _map == null:
		return
	_set_painting(false)
	_stale_cells.clear()
	_map.regenerate()


## The hex under the mouse, picked on what is shown: the real terrain or the
## preview's columns. NO_HEX if none.
func _pick(camera: Camera3D, screen_position: Vector2) -> Vector2i:
	var to_map := _map.global_transform.affine_inverse()
	var origin := to_map * camera.project_ray_origin(screen_position)
	var direction := (to_map.basis * camera.project_ray_normal(screen_position)).normalized()
	var on := _map.grid if _live and _map.grid != null else _grid
	var hex := on.pick(origin, direction)
	return hex if _grid.has_hex(hex) else HexGrid.NO_HEX


## Has the brush paint as the panel says.
func _set_brush() -> void:
	_brush.mode = _panel.mode
	_brush.level = _panel.level
	_brush.size = _panel.brush_size
	_brush.steepness = _panel.steepness
	_brush.roughness = _panel.roughness
	_brush.feature = _panel.feature
	_brush.region = _panel.region


## Turns the finished stroke into one undo step.
func _end_stroke() -> void:
	var stroke := _brush.finish()
	if stroke == null:
		return
	var undo_redo := get_undo_redo()
	# The map node as context puts the step in its scene's history, which also
	# marks the scene as changed.
	undo_redo.create_action("Paint hexes", UndoRedo.MERGE_DISABLE, _map)
	undo_redo.add_do_method(_data, &"set_levels", stroke.levels_after)
	undo_redo.add_do_method(_data, &"set_features", stroke.features_after)
	undo_redo.add_do_method(_data, &"set_regions", stroke.regions_after)
	undo_redo.add_undo_method(_data, &"set_levels", stroke.levels_before)
	undo_redo.add_undo_method(_data, &"set_features", stroke.features_before)
	undo_redo.add_undo_method(_data, &"set_regions", stroke.regions_before)
	# Already painted, so not executed again now.
	undo_redo.commit_action(false)


## Follows changes to `data`, whoever makes them (brush, undo or redo).
func _watch(data: HexMapData) -> void:
	if data == _data:
		return
	if _data != null:
		_data.cells_changed.disconnect(_on_cells_changed)
		_data.features_changed.disconnect(_on_features_changed)
		_data.regions_changed.disconnect(_on_regions_changed)
	_data = data
	if _data != null:
		_data.cells_changed.connect(_on_cells_changed)
		_data.features_changed.connect(_on_features_changed)
		_data.regions_changed.connect(_on_regions_changed)


func _on_cells_changed(indices: PackedInt32Array) -> void:
	_data_dirty = true
	var hexes: Array[Vector2i] = []
	for index in indices:
		hexes.append(HexGrid.offset_to_axial(index % _data.width, index / _data.width))
	if _grid != null:
		for i in hexes.size():
			_grid.heights[hexes[i]] = mini(_data.levels[indices[i]], _map.level_count)
	if _preview != null:
		_preview.update_cells(indices)
	if _map == null or _map.map_data != _data:
		return
	if _preview != null and not _live:
		# The terrain is hidden behind the columns: catch up when they go.
		for hex in hexes:
			_stale_cells[hex] = true
	else:
		_map.update_cells(hexes)


func _on_features_changed(indices: PackedInt32Array) -> void:
	_data_dirty = true
	if _map == null or _map.map_data != _data:
		return
	var hexes: Array[Vector2i] = []
	for index in indices:
		hexes.append(HexGrid.offset_to_axial(index % _data.width, index / _data.width))
	_map.update_features(hexes)

func _on_regions_changed(indices: PackedInt32Array) -> void:
	_data_dirty = true
	if _map == null or _map.map_data != _data:
		return
	var hexes: Array[Vector2i] = []
	for index in indices:
		hexes.append(HexGrid.offset_to_axial(index % _data.width, index / _data.width))
	_map.update_regions(hexes)

func _flush_stale_cells() -> void:
	if _stale_cells.is_empty():
		return
	var hexes: Array[Vector2i] = []
	hexes.assign(_stale_cells.keys())
	_stale_cells.clear()
	_map.update_cells(hexes)
