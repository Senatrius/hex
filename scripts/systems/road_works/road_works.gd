class_name RoadWorks
extends Node3D

signal works_changed

const SOURCE := &"road_works"
const CLEARED := 0.65

@export var landmark_system: LandmarkSystem
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var wave_spawner: WaveSpawner
@export var settlement_growth: SettlementGrowth
@export var kinds: Array[RoadWorkKind] = []
## How many works a chest offers to pick from.
@export_range(1, 5) var offer_size: int = 3
## Always the same offers with the same seed. 0: different every game.
@export var offer_seed: int = 0

@export_group("Look")
@export var spot_color := Color(1.0, 1.0, 1.0, 0.35)
@export var hovered_color := Color(0.45, 0.95, 0.5, 0.95)
@export_range(0.01, 0.5, 0.01) var outline_width: float = 0.08
@export var outline_lift: float = 0.08

var placed: Dictionary[Vector2i, RoadWork] = {}
var hand: Array[RoadWorkKind] = []
var offers: Array[Array] = []

var _placing: RoadWorkKind
var _rng := RandomNumberGenerator.new()
var _right_click := HeldInput.new()
var _outlines: MeshInstance3D
var _ghost: Node3D
var _offer_panel: PanelContainer
var _offer_title: Label
var _offer_row: HBoxContainer
var _count: Label
var _hand_box: VBoxContainer
var _pick_up: Button
var _hint: Label


func _ready() -> void:
	if offer_seed != 0:
		_rng.seed = offer_seed
	_outlines = HexBand.node("Spots")
	_outlines.layers |= ZoomScale.MAP_LAYER
	_outlines.visible = false
	add_child(_outlines)
	_build_ui()
	landmark_system.chest_opened.connect(_on_chest_opened)
	landmark_system.landmarks_changed.connect(_refresh)
	road_builder.road_changed.connect(_on_road_changed)
	road_builder.selector.hex_selected.connect(_on_hex_selected)
	road_builder.selector.selection_cleared.connect(_refresh)
	road_builder.selector.hex_hovered.connect(func(_hex: Vector2i) -> void: _update_spots())
	for started: Signal in [road_builder.card_held_changed, tower_builder.placing_changed,
			settlement_growth.placing_changed]:
		started.connect(func(on: bool) -> void:
			if on:
				stop_placing())
	wave_spawner.wave_started.connect(func(_wave: int) -> void: _refresh())
	wave_spawner.wave_finished.connect(_on_wave_finished)
	tower_builder.add_changes_source(SOURCE, changes_for)
	tower_builder.add_note_source(SOURCE, note_for)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	var right_clicked := _right_click.ended_by(event)
	if is_placing() and (right_clicked or event.is_action_pressed("ui_cancel")):
		stop_placing()
		get_viewport().set_input_as_handled()


func map() -> MapGenerator:
	return road_builder.map


func changes_for(tower: Tower, hex: Vector2i) -> Array[StatChange]:
	var changes: Array[StatChange] = []
	for work in _touching(tower, hex):
		changes.append_array(work.changes_for(tower))
	return changes


func note_for(tower: Tower, hex: Vector2i) -> String:
	var lines: PackedStringArray = []
	for work in _touching(tower, hex):
		lines.append("%s: %s" % [work.kind.display_name, work.kind.description])
	return "\n".join(lines)


func _touching(tower: Tower, hex: Vector2i) -> Array[RoadWork]:
	var found: Array[RoadWork] = []
	for direction in HexGrid.DIRECTIONS:
		var work: RoadWork = placed.get(hex + direction)
		if work != null and not work.changes_for(tower).is_empty() and not found.any(
				func(other: RoadWork) -> bool: return other.kind == work.kind):
			found.append(work)
	return found


func _on_chest_opened(_chest: Chest) -> void:
	if not kinds.is_empty():
		var left := kinds.filter(func(kind: RoadWorkKind) -> bool:
			return kind.towers.is_empty() or kind.towers.any(tower_builder.is_available))
		var offer: Array[RoadWorkKind] = []
		var fitting := _fitting(left)
		if fitting != null:
			left.erase(fitting)
			offer.append(fitting)
		while offer.size() < offer_size and not left.is_empty():
			offer.append(left.pop_at(_rng.randi() % left.size()))
		offers.append(offer)
	_refresh()


func _fitting(from: Array[RoadWorkKind]) -> RoadWorkKind:
	var best: RoadWorkKind = null
	var most := 0
	for kind in from:
		if hand.has(kind) or placed.values().any(func(work: RoadWork) -> bool: return work.kind == kind):
			continue
		var count := tower_builder.towers.values().filter(func(tower: Tower) -> bool:
			return kind.towers.any(func(scene: PackedScene) -> bool:
				return scene.resource_path == tower.scene_file_path)).size()
		if count > most:
			most = count
			best = kind
	return best


func pick(index: int) -> void:
	if offers.is_empty() or index < 0 or index >= offers[0].size():
		return
	var kind: RoadWorkKind = offers.pop_front()[index]
	hand.append(kind)
	works_changed.emit()
	if not road_builder.is_holding() and not tower_builder.is_placing() \
			and not settlement_growth.is_placing() and offers.is_empty():
		start_placing(kind)
	_refresh()


func is_placing() -> bool:
	return _placing != null


func start_placing(kind: RoadWorkKind) -> void:
	if not hand.has(kind):
		return
	road_builder.drop_card()
	tower_builder.placing = -1
	settlement_growth.stop_placing()
	_placing = kind
	_refresh()


func stop_placing() -> void:
	if is_placing():
		_placing = null
		_refresh()


func can_place_at(hex: Vector2i) -> bool:
	var road := road_builder.network
	return road != null and road.has_ground_cell(hex) and not road.has_deck(hex) \
			and hex != road.camp and not placed.has(hex)


func place(kind: RoadWorkKind, hex: Vector2i) -> RoadWork:
	if not hand.has(kind) or not can_place_at(hex):
		return null
	hand.erase(kind)
	var work := _put(kind, hex)
	_after_change()
	return work


func _put(kind: RoadWorkKind, hex: Vector2i) -> RoadWork:
	var work := kind.scene.instantiate() as RoadWork
	work.system = self
	work.kind = kind
	work.hex = hex
	add_child(work)
	placed[hex] = work
	_stand(work, hex)
	return work


func pick_up(hex: Vector2i) -> bool:
	if not placed.has(hex) or wave_spawner.running:
		return false
	_take_back(hex)
	_after_change()
	return true


func _take_back(hex: Vector2i) -> void:
	hand.append(placed[hex].kind)
	placed[hex].queue_free()
	placed.erase(hex)


func _after_change() -> void:
	var cleared := {}
	for hex in placed:
		var at := map().grid.axial_to_world(hex)
		cleared[hex] = [[PackedVector2Array([Vector2(at.x, at.z)]), CLEARED * map().grid.hex_size]]
	map().set_clearings(&"road_works", cleared)
	tower_builder.refresh_changes(SOURCE)
	works_changed.emit()
	_refresh()


func _stand(node: Node3D, hex: Vector2i) -> void:
	var road := road_builder.network
	var cell := road.get_cell(hex)
	var grid := map().grid
	var out := cell.exits[0] if not cell.exits.is_empty() else cell.heading
	var ahead := grid.axial_to_world(hex + HexGrid.DIRECTIONS[out])
	var behind := grid.axial_to_world(cell.previous.hex) if cell.previous != null \
			else grid.axial_to_world(hex)
	var along := ahead - behind
	along.y = 0.0
	node.global_transform = map().global_transform * Transform3D(
			Basis.looking_at(along.normalized()).scaled(Vector3.ONE * grid.hex_size),
			road.road_point(cell))


func _on_road_changed() -> void:
	var lost := false
	for hex: Vector2i in placed.keys():
		if road_builder.network.has_ground_cell(hex) and not road_builder.network.has_deck(hex):
			_stand(placed[hex], hex)
		else:
			_take_back(hex)
			lost = true
	if lost:
		_after_change()
	else:
		_refresh()


func _on_hex_selected(hex: Vector2i) -> void:
	if is_placing() and can_place_at(hex):
		var kind := _placing
		_placing = null
		place(kind, hex)
	_refresh()


func _on_wave_finished(_wave: int) -> void:
	for work: RoadWork in placed.values():
		work.reset()
	_refresh()


func refresh_outlines() -> void:
	_update_spots()


func _update_spots() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_outlines.visible = is_placing()
	_update_hint()
	if not is_placing():
		return
	var hovered := road_builder.selector.hovered_hex
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hex in road_builder.network.road_cells():
		if can_place_at(hex):
			st.set_color(hovered_color if hex == hovered else spot_color)
			HexBand.add(st, map().grid, hex, outline_width, outline_lift)
	_outlines.mesh = st.commit()
	_outlines.global_transform = map().global_transform
	if can_place_at(hovered):
		_ghost = _placing.scene.instantiate()
		_ghost.set_script(null)
		add_child(_ghost)
		_stand(_ghost, hovered)


func _refresh() -> void:
	if _placing != null and not hand.has(_placing):
		_placing = null
	_update_spots()
	_update_offer()
	_update_hand()


func _update_hint() -> void:
	_hint.visible = is_placing()
	if not is_placing():
		return
	_hint.text = "%s: %s\nClick a road cell. Right-click or Esc cancels." % [
			_placing.display_name, _placing.description]


func _update_offer() -> void:
	_offer_panel.visible = not offers.is_empty()
	if offers.is_empty() or _offer_row.get_meta(&"offer", []) == offers[0]:
		return
	_offer_row.set_meta(&"offer", offers[0])
	for child in _offer_row.get_children():
		child.queue_free()
	for index in offers[0].size():
		_offer_row.add_child(_make_offer(offers[0][index], index))


func _make_offer(kind: RoadWorkKind, index: int) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 190.0
	var icon := TextureRect.new()
	icon.texture = kind.map_icon
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(icon)
	Ui.button(box, kind.display_name, pick.bind(index))
	var text := Ui.paragraph(box, kind.description)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return box


func _update_hand() -> void:
	var chests := landmark_system.chests()
	var opened := chests.filter(func(chest: Chest) -> bool: return chest.opened).size()
	_count.visible = not chests.is_empty()
	_count.text = "Chests %d/%d" % [opened, chests.size()]
	var shown: Array = _hand_box.get_meta(&"hand", [])
	if shown != hand:
		_hand_box.set_meta(&"hand", hand.duplicate())
		for child in _hand_box.get_children():
			child.queue_free()
		for kind in hand:
			var button := Ui.button(_hand_box, "Place " + kind.display_name.to_lower(), func() -> void:
				if _placing == kind:
					stop_placing()
				else:
					start_placing(kind))
			button.tooltip_text = kind.description
			button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var selected: RoadWork = placed.get(road_builder.selector.selected_hex)
	_pick_up.visible = selected != null and not is_placing() and not wave_spawner.running
	if selected != null:
		_pick_up.text = "Pick up " + selected.kind.display_name.to_lower()


const TOP := 70.0


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RoadWorksUI"
	add_child(layer)
	var column := Ui.column(layer)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	column.grow_vertical = Control.GROW_DIRECTION_END
	column.offset_top = TOP
	column.offset_bottom = TOP
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count = Ui.label(column)
	_hand_box = Ui.column(column)
	_hand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pick_up = Ui.button(column, "", func() -> void: pick_up(road_builder.selector.selected_hex))
	_pick_up.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hint = Ui.label(column)
	var screen := CenterContainer.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	_offer_panel = PanelContainer.new()
	_offer_panel.visible = false
	screen.add_child(_offer_panel)
	var margin := Ui.margin(_offer_panel, 16)
	var box := Ui.column(margin)
	_offer_title = Ui.label(box, "A chest! Pick one to build onto your road:")
	_offer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offer_row = Ui.row(box, 16)


func save_state() -> Dictionary:
	var on_road := {}
	for hex in placed:
		on_road[hex] = placed[hex].kind.resource_path
	return {
		"placed": on_road,
		"hand": SaveFile.paths_of(hand),
		"offers": offers.map(SaveFile.paths_of),
		"seed": _rng.seed,
		"dice": _rng.state,
	}


func load_state(state: Dictionary) -> void:
	hand = _kinds_at(state["hand"])
	offers.clear()
	for offer: PackedStringArray in state["offers"]:
		offers.append(_kinds_at(offer))
	_rng.seed = state["seed"]
	_rng.state = state["dice"]
	for hex: Vector2i in state["placed"]:
		_put(load(state["placed"][hex]), hex)
	_after_change()


static func _kinds_at(paths: PackedStringArray) -> Array[RoadWorkKind]:
	var found: Array[RoadWorkKind] = []
	for path in paths:
		found.append(load(path))
	return found
