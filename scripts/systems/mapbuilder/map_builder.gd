class_name MapBuilder
extends Node3D
## Where maps are painted in the game: on the real terrain, as any kind of land
## there is, and tried out at the press of a button. Made for the developer for
## now, so the sea map only offers it in debug builds; the panels are
## placeholders. The work is done by MapBrush (painting), MapDraft (files),
## MapHistory (undo) and MapCheck (what is wrong with a map).
##
## Left mouse paints, Ctrl+click picks a hex's level; the camera moves as in
## the game.

## The map changed, or what can be undone.
signal changed
## The map being made is another one, or another kind of land.
signal map_shown
## MapCheck has looked again.
signal checked(problems: Array[MapCheck.Problem])

const PATH := "res://scenes/map_builder.tscn"
## Seconds without painting before the map is checked again.
const CHECK_AFTER := 0.5
## How far beside a landmark still points at it, when clearing (a part of
## hex_size).
const LANDMARK_REACH := 0.55

@export var settings: MapBuilderSettings
@export var map_scene: PackedScene
@export var camera: RtsCamera
@export var sun: DirectionalLight3D
@export var sky: WorldEnvironment
@export var panel: MapBuilderPanel
@export var brush_color := Color(1.0, 1.0, 1.0, 0.9)
## Width of the outline round the brush, as a part of hex_size.
@export_range(0.01, 0.5, 0.01) var brush_width: float = 0.12
@export var brush_lift: float = 0.08


## What is being worked on. It stays while a map is tried out.
class Session:
	var draft: MapDraft
	var history := MapHistory.new()
	var brush := MapBrush.new()
	## Where the camera was, or empty for over the island.
	var view: Dictionary = {}

	func _init(p_draft: MapDraft) -> void:
		draft = p_draft


static var _session: Session

var draft: MapDraft:
	get:
		return _session.draft
var brush: MapBrush:
	get:
		return _session.brush
var history: MapHistory:
	get:
		return _session.history
var map: MapGenerator

## The map data whose changes the map follows.
var _watched: HexMapData
## Only the names on the map and the landmarks' models.
var _places: Node3D
var _outline: MeshInstance3D
var _outline_material: MarkMaterial
var _hovered := HexGrid.NO_HEX
var _until_check := -1.0
## The check on its way on another thread, or null, and that thread's task.
var _check: MapCheck
var _check_task := -1
## The map is being built: nothing can be painted yet.
var _is_loading := false
## Counts the times a map was shown, so one that is overtaken stops.
var _shown := 0
## The light as the scene has it, for lands without a look of their own.
var _usual_light: Dictionary = {}


## Leaves the current scene for the map builder.
static func enter(tree: SceneTree) -> void:
	tree.change_scene_to_file(PATH)


func _ready() -> void:
	_usual_light = {"color": sun.light_color, "energy": sun.light_energy, "sky": sky.environment}
	_outline = MeshInstance3D.new()
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline_material = HexBand.material()
	add_child(_outline)
	if _session == null:
		_session = Session.new(MapDraft.create("New map", settings.lands[0].id,
				MapDraft.blank(settings.sizes[0].hexes, settings.sizes[0].hexes)))
	panel.set_up(self)
	_show_map()


func _exit_tree() -> void:
	# A worker must be waited for before it is forgotten.
	if _check != null:
		WorkerThreadPool.wait_for_task_completion(_check_task)
		_check = null


func _notification(what: int) -> void:
	# The window is being closed (Alt+F4 too).
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_keep()


func _process(delta: float) -> void:
	if _check != null and WorkerThreadPool.is_task_completed(_check_task):
		WorkerThreadPool.wait_for_task_completion(_check_task)
		var done := _check
		_check = null
		# Painted on meanwhile: the next one has the last word.
		if _until_check < 0.0:
			checked.emit(done.problems)
	if _is_loading or _check != null or _until_check < 0.0 or brush.is_painting():
		return
	_until_check -= delta
	if _until_check < 0.0:
		_check = MapCheck.new(map, land().flooded_level)
		_check_task = WorkerThreadPool.add_task(_check.run)


# Before the panels: a stroke may end over one of them.
func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
		_end_stroke()


func _unhandled_input(event: InputEvent) -> void:
	if _is_loading:
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		_hover(_pick(motion.position))
		if brush.is_painting():
			brush.move_to(_hovered)
			get_viewport().set_input_as_handled()
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		panel.let_go()
		var hex := _pick(button.position)
		if button.ctrl_pressed:
			if hex != HexGrid.NO_HEX:
				brush.level = maxi(map.grid.get_height(hex), 0)
				changed.emit()
		else:
			brush.begin(hex)
		_hover(hex)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or _is_loading:
		return
	if key.keycode == KEY_BRACKETLEFT or key.keycode == KEY_BRACKETRIGHT:
		set_brush_size(brush.size + (1 if key.keycode == KEY_BRACKETRIGHT else -1))
	elif event.is_action_pressed(&"ui_redo", true, true):
		redo()
	elif event.is_action_pressed(&"ui_undo", true, true):
		undo()
	else:
		return
	get_viewport().set_input_as_handled()


func land() -> Biome:
	return settings.land(draft.land)


## Makes the map another kind of land; what is painted stays.
func set_land(to: Biome) -> void:
	if to.id == draft.land:
		return
	draft.land = to.id
	draft.is_changed = true
	_session.view = camera.save_state()
	_show_map()


## Works on `other` from now on. The one before is saved first. Returns
## whether that went well.
func open(other: MapDraft) -> bool:
	if not _keep():
		return false
	var used := brush
	_session = Session.new(other)
	_session.brush = used
	_show_map()
	return true


func undo() -> void:
	_go_back_and_forth(history.undo)


func redo() -> void:
	_go_back_and_forth(history.redo)


func _go_back_and_forth(step: Callable) -> void:
	if brush.is_painting() or _is_loading:
		return
	map.settle()
	var edit: MapEdit = step.call()
	if edit is MapResize:
		draft.is_changed = true
		var shift := (edit as MapResize).shift
		_show_resized(shift if history.did_last(edit) else -shift)
	else:
		_on_painted()


## Gives the map another width and height. `keep` is what stays in place (see
## MapResize). Returns how many hexes of land were cut off.
func resize(width: int, height: int, keep: Vector2i) -> int:
	_end_stroke()
	if _is_loading or (width == draft.data.width and height == draft.data.height):
		return 0
	var edit := MapResize.new(draft.data, width, height, keep)
	map.settle()
	edit.redo()
	history.add(edit)
	draft.is_changed = true
	_show_resized(edit.shift)
	return edit.lost_land()


## Shows the map again after everything on it moved by `shift` columns and
## rows, with the camera still over the same land.
func _show_resized(shift: Vector2i) -> void:
	var view := camera.save_state()
	# Maps lie with their middle at zero, so that moves things too.
	var moved := Vector3(1.5 * shift.y, 0.0, HexGrid.SQRT3 * shift.x) * map.hex_size + map.grid.origin \
			- HexGrid.origin_of(draft.data.width, draft.data.height, map.hex_size)
	view["focus"] += map.global_transform.basis * moved
	_session.view = view
	_show_map()


func set_brush_size(size: int) -> void:
	brush.size = clampi(size, 1, MapBrush.MAX_SIZE)
	_hover(_hovered)
	changed.emit()


func save() -> Error:
	return draft.save()


## Plays the map as it is, from the beginning.
func try_out() -> void:
	if not _keep():
		return
	_session.view = camera.save_state()
	var island := BuiltIsland.new(draft, land(), settings.waves)
	IslandSave.erase_of(island)
	IslandScene.play(get_tree(), island)


func leave() -> void:
	if not _keep():
		return
	_session = null
	IslandScene.last_played = null
	IslandScene.leave(get_tree())


func look_at_hex(hex: Vector2i) -> void:
	var at := map.grid.axial_to_world(hex)
	at.y = map.grid.level_to_y(map.grid.get_height(hex))
	camera.glide_to(map.global_transform * at)


## Saves the draft if there is anything new in it.
func _keep() -> bool:
	_end_stroke()
	if not draft.is_changed:
		return true
	var error := save()
	if error != OK:
		panel.say("The map couldn't be saved: %s" % error_string(error))
	return error == OK


## Loads the draft's map behind a cover, and all that can be painted on it, so
## that painting never has to wait for something.
func _show_map() -> void:
	_shown += 1
	var this_one := _shown
	_is_loading = true
	panel.cover("Loading the map...")
	# The cover has to be on screen before the work begins.
	await _frames(2)
	if this_one != _shown or not is_inside_tree():
		return
	_build_map()
	var first := FirstDraw.of(camera, map.meshes(), _models())
	await _frames(FirstDraw.FRAMES)
	first.queue_free()
	if this_one != _shown:
		return
	_is_loading = false
	panel.uncover()


func _frames(count: int) -> void:
	for i in count:
		if is_inside_tree():
			await get_tree().process_frame


## One of every model and name that can be put on the map.
func _models() -> Array[Node3D]:
	var models: Array[Node3D] = []
	for kind in settings.landmarks:
		models.append(_landmark_model(kind))
	for feature in map.features:
		models.append(_name_tag(feature.display_name))
		if feature.town != null and feature.town.landmark != null:
			models.append(feature.town.landmark.instantiate())
	return models


## Builds the terrain from the draft, as its kind of land.
func _build_map() -> void:
	if map != null:
		remove_child(map)
		map.queue_free()
	map = map_scene.instantiate()
	var data := draft.data
	# The same way the game sets one up.
	var island := Island.new()
	island.map_data = data
	land().give_to(island)
	island.set_up(map)
	map.sites_changed.connect(_show_places)
	add_child(map)
	_places = null
	_show_places()
	sun.light_color = _usual_light["color"]
	sun.light_energy = _usual_light["energy"]
	sky.environment = _usual_light["sky"]
	if land().look != null:
		land().look.light(sun, sky)
	brush.use(data, map.level_count)
	brush.level = mini(brush.level, map.level_count)
	brush.region = brush.region if brush.region <= map.regions.size() else 0
	_watch(data)
	camera.map = map
	if _session.view.is_empty():
		camera.go_over_island()
	else:
		camera.load_state(_session.view)
	map_shown.emit()
	_on_painted()


## Follows changes to `data`, whoever makes them (brush, undo or redo).
func _watch(data: HexMapData) -> void:
	if data == _watched:
		return
	if _watched != null:
		_watched.cells_changed.disconnect(_on_cells_changed)
		_watched.features_changed.disconnect(_on_features_changed)
		_watched.regions_changed.disconnect(_on_regions_changed)
	_watched = data
	data.cells_changed.connect(_on_cells_changed)
	data.features_changed.connect(_on_features_changed)
	data.regions_changed.connect(_on_regions_changed)


func _on_cells_changed(indices: PackedInt32Array) -> void:
	map.update_cells(_hexes(indices))


func _on_features_changed(indices: PackedInt32Array) -> void:
	map.update_features(_hexes(indices))


func _on_regions_changed(indices: PackedInt32Array) -> void:
	map.update_regions(_hexes(indices))


func _hexes(indices: PackedInt32Array) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for index in indices:
		@warning_ignore("integer_division")
		hexes.append(HexGrid.offset_to_axial(index % draft.data.width, index / draft.data.width))
	return hexes


func _end_stroke() -> void:
	if not brush.is_painting():
		return
	var stroke := brush.finish()
	if stroke != null:
		history.add(stroke)
		draft.is_changed = true
	_on_painted()


func _on_painted() -> void:
	_until_check = CHECK_AFTER
	_hover(_hovered)
	changed.emit()


## The hex under `at` on the screen. To clear places, pointing at a landmark's
## model or name counts as pointing at its hex: they stand up over the hexes
## behind it.
func _pick(at: Vector2) -> Vector2i:
	if brush.clears_features():
		var landmark := _landmark_at(at)
		if landmark != HexGrid.NO_HEX:
			return landmark
	var to_map := map.global_transform.affine_inverse()
	var hex := map.grid.pick(to_map * camera.project_ray_origin(at),
			(to_map.basis * camera.project_ray_normal(at)).normalized())
	return hex if map.grid.has_hex(hex) else HexGrid.NO_HEX


## The landmark whose model or name is at `at` on the screen, or NO_HEX. The
## one nearest the camera if there are more.
func _landmark_at(at: Vector2) -> Vector2i:
	var found := HexGrid.NO_HEX
	var nearest := INF
	var reach := camera.global_basis.x * map.grid.hex_size * LANDMARK_REACH
	for hex in map.landmarks:
		var foot := map.global_transform * _spot(hex)
		var top := map.global_transform * (_spot(hex) + _name_offset())
		var away := camera.global_position.distance_squared_to(foot)
		if away >= nearest or camera.is_position_behind(foot) or camera.is_position_behind(top):
			continue
		var from := camera.unproject_position(foot)
		var closest := Geometry2D.get_closest_point_to_segment(at, from, camera.unproject_position(top))
		if closest.distance_to(at) <= from.distance_to(camera.unproject_position(foot + reach)):
			nearest = away
			found = hex
	return found


## Outlines what the brush would paint round `hex`.
func _hover(hex: Vector2i) -> void:
	_hovered = hex
	var cells := brush.cells(hex)
	if cells.is_empty():
		_outline.mesh = null
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(brush_color)
	HexBand.add_outline(st, map.grid, cells, brush_width, brush_lift)
	_outline.mesh = st.commit()
	_outline.material_override = _outline_material
	_outline.global_transform = map.global_transform


## Puts the landmarks' models on the map, and names on every place.
func _show_places() -> void:
	if _places != null:
		_places.queue_free()
	_places = Node3D.new()
	map.add_child(_places)
	for site in map.sites:
		_name_place(site.heart(map.grid), site.feature.display_name)
	for hex in map.landmarks:
		var feature := map.landmarks[hex]
		_name_place(hex, feature.display_name)
		var kind := settings.landmarks.filter(
				func(each: LandmarkKind) -> bool: return each.feature == feature)
		if kind.is_empty():
			continue
		var model := _landmark_model(kind[0])
		model.transform = Transform3D(Basis.from_scale(Vector3.ONE * map.grid.hex_size), _spot(hex))
		_places.add_child(model)


func _landmark_model(kind: LandmarkKind) -> Node3D:
	var model := kind.scene.instantiate() as Node3D
	# Only its looks: there is no game here for it to work in.
	model.set_script(null)
	return model


func _name_place(hex: Vector2i, text: String) -> void:
	var label := _name_tag(text)
	label.position = _spot(hex) + _name_offset()
	_places.add_child(label)


## Where a place's name hangs, from its hex.
func _name_offset() -> Vector3:
	return Vector3.UP * map.grid.hex_size * 2.2


func _name_tag(text: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.no_depth_test = true
	label.pixel_size = 0.0007
	label.outline_size = 10
	return label


func _spot(hex: Vector2i) -> Vector3:
	var at := map.grid.axial_to_world(hex)
	at.y = map.grid.surface_y(Vector2(at.x, at.z), map.grid.get_height(hex))
	return at
