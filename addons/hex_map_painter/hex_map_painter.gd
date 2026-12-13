@tool
extends EditorPlugin
## Paints a MapGenerator's map data in the 3D viewport. Select the Map node and
## press Paint in the panel on the right of the 3D editor. With Live terrain on,
## the real terrain is rebuilt around the brush as you paint; with it off, the
## terrain is swapped for a quick preview of plain hex columns, and is brought
## up to date when you stop painting. Each stroke is one undo step, and the map
## data file is saved with the scene.

const PainterPanel := preload("painter_panel.gd")
const HexMapPreview := preload("hex_map_preview.gd")
## Furthest a Mountain or Valley slope reaches past the brush, in hexes.
const MAX_SLOPE_REACH := 40
## At full roughness, how many hexes further out or closer in a slope may
## run than a perfect cone.
const SLOPE_NOISE_HEXES := 2.5

var _panel: PainterPanel
var _map: MapGenerator
## The map data being watched for changes, to know when it needs saving.
var _data: HexMapData
var _data_dirty := false
## While painting: the preview and an unwarped grid of the data to pick on.
var _preview: HexMapPreview
var _grid: HexGrid
## During a stroke: each touched cell's level (and feature) before the
## stroke, by index.
var _stroke: Dictionary = {}
var _feature_stroke: Dictionary = {}
var _region_stroke: Dictionary = {}
var _stroking := false
## Painting on the real terrain (see the panel's Live terrain).
var _live := false
## Hexes changed while the column preview hid the terrain, to update it after.
var _stale_cells: Dictionary[Vector2i, bool] = {}
## The brush's last hex in this stroke, to fill in hexes a fast drag skips.
var _last_centre := HexGrid.NO_HEX
## Flatten: the level of the hex the stroke started on.
var _flatten_level := 0
## Makes Mountain and Valley slopes uneven. Fixed, so painting the same thing
## twice gives the same result.
var _slope_noise := _make_slope_noise()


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
		if _stroking and hex != HexGrid.NO_HEX:
			_stroke_to(hex)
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
			_feature_stroke.clear()
			_last_centre = HexGrid.NO_HEX
			_flatten_level = maxi(_grid.get_height(hex), 0)
			_stroke_to(hex)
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


## The hexes a brush centred on `centre` covers.
func _brush_cells(centre: Vector2i) -> Array[Vector2i]:
	return _cells_within(centre, _panel.brush_size - 1)


## The map's hexes at most `reach` steps from `centre`.
func _cells_within(centre: Vector2i, reach: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if centre == HexGrid.NO_HEX:
		return cells
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			var hex := centre + Vector2i(q, r)
			if _grid.has_hex(hex):
				cells.append(hex)
	return cells


## Moves the stroke to `centre`, painting every hex on the way from the last
## one, so a fast drag leaves no gaps.
func _stroke_to(centre: Vector2i) -> void:
	if centre == _last_centre:
		return
	var path: Array[Vector2i] = [centre]
	if _last_centre != HexGrid.NO_HEX:
		path = HexGrid.line(_last_centre, centre).slice(1)
	_last_centre = centre
	for hex in path:
		match _panel.mode:
			PainterPanel.Mode.FEATURE:
				_data.set_features(_feature_changes(hex))
			PainterPanel.Mode.REGION:
				_data.set_regions(_region_changes(hex))
			_:
				_data.set_levels(_brush_changes(hex))


## The new feature of every cell under the brush at `centre`, by index.
## Water gets none.
func _feature_changes(centre: Vector2i) -> Dictionary:
	var changes := {}
	for hex in _brush_cells(centre):
		var index := _index(hex)
		var feature := _panel.feature if _data.levels[index] > 0 else 0
		if not _feature_stroke.has(index):
			_feature_stroke[index] = _data.get_feature(index % _data.width, index / _data.width)
		changes[index] = feature
	return changes

func _region_changes(centre: Vector2i) -> Dictionary:
	var changes := {}
	for hex in _brush_cells(centre):
		var index := _index(hex)
		var region := _panel.region if _data.levels[index] > 0 else 0
		if not _region_stroke.has(index):
			_region_stroke[index] = _data.get_region(index % _data.width, index / _data.width)
		changes[index] = region
	return changes

## The new level of every cell the brush changes at `centre`, by index.
func _brush_changes(centre: Vector2i) -> Dictionary:
	var changes := {}
	var top := _map.level_count
	match _panel.mode:
		PainterPanel.Mode.SET, PainterPanel.Mode.FLATTEN:
			var level := _panel.level if _panel.mode == PainterPanel.Mode.SET else _flatten_level
			for hex in _brush_cells(centre):
				_change(changes, hex, level)
		PainterPanel.Mode.RAISE, PainterPanel.Mode.LOWER:
			var step := 1 if _panel.mode == PainterPanel.Mode.RAISE else -1
			for hex in _brush_cells(centre):
				# Once per stroke, or going back over a hex would keep going.
				if not _stroke.has(_index(hex)):
					_change(changes, hex, clampi(_level(hex) + step, 0, top))
		PainterPanel.Mode.SMOOTH:
			# Read every level first, so the result does not depend on the order
			# cells are visited in.
			var targets := {}
			for hex in _brush_cells(centre):
				var total := _level(hex)
				var count := 1
				for direction in 6:
					var next := _grid.neighbour(hex, direction)
					if _grid.has_hex(next):
						total += _level(next)
						count += 1
				targets[hex] = roundi(float(total) / count)
			for hex: Vector2i in targets:
				_change(changes, hex, targets[hex])
		PainterPanel.Mode.MOUNTAIN, PainterPanel.Mode.VALLEY:
			_slope_changes(changes, centre, _panel.mode == PainterPanel.Mode.MOUNTAIN)
		PainterPanel.Mode.ERODE:
			_erode_changes(changes, centre)
	return changes


## One pass of erosion (as in Catlike Coding's Hex Map, part 24): every cliff
## top under the brush, a hex with a neighbour two or more levels lower, moves
## one level down onto one of those neighbours. Material is moved, not lost.
## The highest hexes go first, and the neighbour is picked by position, so the
## same stroke always erodes the same way.
func _erode_changes(changes: Dictionary, centre: Vector2i) -> void:
	var cells := _brush_cells(centre)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _level_now(changes, a) > _level_now(changes, b))
	for hex in cells:
		var level := _level_now(changes, hex)
		var lower: Array[Vector2i] = []
		for direction in 6:
			var next := _grid.neighbour(hex, direction)
			if _grid.has_hex(next) and _level_now(changes, next) <= level - 2:
				lower.append(next)
		if lower.is_empty():
			continue
		var target := lower[absi(hash(hex)) % lower.size()]
		_change(changes, hex, level - 1)
		_change(changes, target, _level_now(changes, target) + 1)


## A hex's level, counting changes not applied yet.
func _level_now(changes: Dictionary, hex: Vector2i) -> int:
	var index := _index(hex)
	return changes[index] if changes.has(index) else _data.levels[index]


## A flat top (or floor) the size of the brush at Level, with slopes falling
## (or rising) steepness levels per hex until they meet the ground. Mountains
## only raise and valleys only lower, so overlapping strokes merge into
## ridges and valleys.
func _slope_changes(changes: Dictionary, centre: Vector2i, raise: bool) -> void:
	var flat := _panel.brush_size - 1
	var steepness := _panel.steepness
	var roughness := _panel.roughness
	# Far enough for a slope from the top level down to water, pushed out as
	# far as the noise can push it.
	var reach := flat + ceili(_map.level_count / steepness + roughness * SLOPE_NOISE_HEXES)
	for hex in _cells_within(centre, mini(reach, MAX_SLOPE_REACH)):
		var away := float(maxi(HexGrid.distance(hex, centre) - flat, 0))
		# Noise pushes the slope out or pulls it in: spurs and gullies. It fades
		# in over the first two hexes, so the top always reaches Level.
		var wobble := roughness * SLOPE_NOISE_HEXES * _slope_noise_at(hex)
		away = maxf(away + wobble * minf(away * 0.5, 1.0), 0.0)
		var drop := floori(away * steepness)
		var current := _level(hex)
		if raise:
			var height := _panel.level - drop
			if height > current:
				_change(changes, hex, mini(height, _map.level_count))
		else:
			var depth := _panel.level + drop
			if depth < current:
				_change(changes, hex, maxi(depth, 0))


## Records `level` for `hex` in `changes`, remembering its level before the
## stroke for undo.
func _change(changes: Dictionary, hex: Vector2i, level: int) -> void:
	var index := _index(hex)
	if not _stroke.has(index):
		_stroke[index] = _data.levels[index]
	changes[index] = level


func _index(hex: Vector2i) -> int:
	var offset := HexGrid.axial_to_offset(hex)
	return _data.index_of(offset.x, offset.y)


func _level(hex: Vector2i) -> int:
	return _data.levels[_index(hex)]


## Between -1 and 1, changing smoothly over a few hexes.
func _slope_noise_at(hex: Vector2i) -> float:
	var position := _grid.axial_to_world(hex) / _grid.hex_size
	return clampf(_slope_noise.get_noise_2d(position.x, position.z) * 1.6, -1.0, 1.0)


static func _make_slope_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.07
	noise.fractal_octaves = 2
	return noise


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
	var features_before := {}
	var features_after := {}
	var regions_before := {}
	var regions_after := {}
	for index: int in _feature_stroke:
		if _data.features[index] != _feature_stroke[index]:
			features_before[index] = _feature_stroke[index]
			features_after[index] = _data.features[index]
	_feature_stroke.clear()

	for index: int in _region_stroke:
		if _data.regions[index] != _region_stroke[index]:
			regions_before[index] = _region_stroke[index]
			regions_after[index] = _data.regions[index]
	_feature_stroke.clear()

	if after.is_empty() and features_after.is_empty() and regions_after.is_empty():
		return
	var undo_redo := get_undo_redo()
	# The map node as context puts the step in its scene's history, which also
	# marks the scene as changed.
	undo_redo.create_action("Paint hexes", UndoRedo.MERGE_DISABLE, _map)
	if not after.is_empty():
		undo_redo.add_do_method(_data, &"set_levels", after)
		undo_redo.add_undo_method(_data, &"set_levels", before)
	if not features_after.is_empty():
		undo_redo.add_do_method(_data, &"set_features", features_after)
		undo_redo.add_undo_method(_data, &"set_features", features_before)
	if not regions_after.is_empty():
		undo_redo.add_do_method(_data, &"set_regions", regions_after)
		undo_redo.add_undo_method(_data, &"set_regions", regions_before)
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
