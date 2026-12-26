class_name LandmarkSystem
extends Node3D
## Puts the landmarks painted on the map (MapGenerator.landmarks) on the board,
## and wakes those the road runs next to. They stay awake for as long as that
## road stands. Towers in reach of a TowerLandmark get its stat changes, also
## while placing them.
##
## Scene setup: a node with this script in the main scene. Its exports default
## to the siblings named RoadBuilder, TowerBuilder and WaveSpawner; `kinds` must
## be filled in there (loading them from this script would go in a circle).

## Landmarks were placed, or some woke up or fell asleep.
signal landmarks_changed
## The road ran past a chest for the first time.
signal chest_opened(chest: Chest)

const SOURCE := &"landmarks"

@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var wave_spawner: WaveSpawner
## The scene for each landmark feature.
@export var kinds: Array[LandmarkKind] = []

@export_group("Labels")
@export var label_scale: ZoomScale = preload("res://resources/zoom_scales/label.tres")
@export var awake_color := Color(0.75, 0.95, 0.7)
@export var asleep_color := Color(0.82, 0.82, 0.82)

## Every landmark, by its hex.
var landmarks: Dictionary[Vector2i, Landmark] = {}

var _labels: Dictionary[Vector2i, Label3D] = {}
var _label_scaler: ZoomScaler


func _ready() -> void:
	if road_builder == null:
		road_builder = get_parent().get_node_or_null("RoadBuilder") as RoadBuilder
	if tower_builder == null:
		tower_builder = get_parent().get_node_or_null("TowerBuilder") as TowerBuilder
	if wave_spawner == null:
		wave_spawner = get_parent().get_node_or_null("WaveSpawner") as WaveSpawner
	_label_scaler = ZoomScaler.new(label_scale)
	add_child(_label_scaler)
	map().sites_changed.connect(_place_all)
	road_builder.road_changed.connect(_update_road)
	road_builder.preview_changed.connect(_update_tempted)
	road_builder.selector.hex_hovered.connect(func(_hex: Vector2i) -> void: _update_labels())
	_place_all()
	tower_builder.add_note_source(SOURCE, note_for)
	tower_builder.add_changes_source(SOURCE, changes_for)


func map() -> MapGenerator:
	return road_builder.map


## The stat changes awake landmarks make to `tower` on `hex`. Several of one
## kind don't add up.
func changes_for(tower: Tower, hex: Vector2i) -> Array[StatChange]:
	var changes: Array[StatChange] = []
	for landmark in _helping(tower, hex):
		if landmark.awake:
			changes.append_array(landmark.changes)
	return changes


## Every chest on the map, opened or not.
func chests() -> Array[Chest]:
	var found: Array[Chest] = []
	for landmark: Landmark in landmarks.values():
		if landmark is Chest:
			found.append(landmark)
	return found


## What landmarks near `hex` do for `tower`, for the player.
func note_for(tower: Tower, hex: Vector2i) -> String:
	var lines: PackedStringArray = []
	for landmark in _helping(tower, hex):
		if landmark.awake:
			lines.append("%s: %s" % [landmark.title, landmark.summary])
		else:
			lines.append("%s nearby, still asleep: run the road past it." % landmark.title)
	return "\n".join(lines)


## The landmarks that change `tower` when it stands on `hex`: one of each
## kind, an awake one if there is.
func _helping(tower: Tower, hex: Vector2i) -> Array[TowerLandmark]:
	var best: Dictionary[String, TowerLandmark] = {}
	for landmark: Landmark in landmarks.values():
		var helper := landmark as TowerLandmark
		if helper == null or not helper.affects(tower) \
				or HexGrid.distance(helper.hex, hex) > helper.reach:
			continue
		if not best.has(helper.title) or (helper.awake and not best[helper.title].awake):
			best[helper.title] = helper
	var found: Array[TowerLandmark] = []
	found.assign(best.values())
	return found


## Puts one on every hex painted with one.
func _place_all() -> void:
	for hex in landmarks:
		landmarks[hex].queue_free()
		_labels[hex].queue_free()
	landmarks.clear()
	_labels.clear()
	var grid := map().grid
	if grid == null:
		return
	for hex in map().landmarks:
		var feature := map().landmarks[hex]
		var scene := _scene_of(feature)
		if scene == null:
			push_warning("No LandmarkKind for the feature %s." % feature.display_name)
			continue
		var landmark := scene.instantiate() as Landmark
		landmark.system = self
		landmark.hex = hex
		landmark.title = feature.display_name
		var spot := grid.axial_to_world(hex)
		spot.y = grid.surface_y(Vector2(spot.x, spot.z), grid.get_height(hex))
		landmark.transform = Transform3D(Basis.from_scale(Vector3.ONE * grid.hex_size), spot)
		add_child(landmark)
		landmark.global_transform = map().global_transform * landmark.transform
		landmarks[hex] = landmark
		_labels[hex] = _make_label(landmark)
	_update_road()
	landmarks_changed.emit()


func _scene_of(feature: HexFeature) -> PackedScene:
	for kind in kinds:
		if kind != null and kind.feature == feature:
			return kind.scene
	return null


## Wakes the landmarks that have road next to them.
func _update_road() -> void:
	var road := road_builder.network
	if road == null:
		return
	var hexes := road.road_cells()
	var changed := false
	for hex in landmarks:
		var landmark := landmarks[hex]
		var in_reach: Dictionary[Vector2i, bool] = {}
		var awake := false
		for cell in hexes:
			var away := HexGrid.distance(cell, hex)
			awake = awake or away == 1
			if away <= landmark.reach:
				in_reach[cell] = true
		var was := landmark.awake
		landmark.set_road(awake, in_reach)
		changed = changed or landmark.awake != was
	_update_labels()
	if changed:
		tower_builder.refresh_changes(SOURCE)
		landmarks_changed.emit()


## Lights up those the held piece would wake.
func _update_tempted() -> void:
	for hex in landmarks:
		landmarks[hex].set_tempted(road_builder.planned_hexes.any(
				func(cell: Vector2i) -> bool: return HexGrid.distance(cell, hex) == 1))
	_update_labels()


## Its name floats over it; what it does shows when it is pointed at or the
## held piece would wake it.
func _make_label(landmark: Landmark) -> Label3D:
	var size := map().grid.hex_size
	var label := Label3D.new()
	label.name = "LandmarkLabel"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.008 * size
	add_child(label)
	label.global_position = landmark.global_position + Vector3.UP * 2.0 * size
	_label_scaler.track(label, Vector3.ZERO, ZoomScaler.Mode.LABEL)
	return label


func _update_labels() -> void:
	for hex in _labels:
		var landmark := landmarks[hex]
		var text := landmark.title
		if landmark.is_tempted():
			text += "\n" + landmark.tempt_text()
		elif road_builder.selector.hovered_hex == hex:
			text += "\n" + landmark.hover_text()
		_labels[hex].text = text
		_labels[hex].modulate = awake_color if landmark.awake or landmark.is_tempted() \
				else asleep_color


## Everything else about landmarks follows from the road.
func save_state() -> Dictionary:
	var opened: Array[Vector2i] = []
	for chest in chests():
		if chest.opened:
			opened.append(chest.hex)
	return {"opened": opened}


func load_state(state: Dictionary) -> void:
	for chest in chests():
		if state["opened"].has(chest.hex):
			chest.set_opened()
