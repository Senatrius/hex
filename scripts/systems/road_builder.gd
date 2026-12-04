class_name RoadBuilder
extends Node3D
## Builds the road. Click a land hex to set the camp, click a hex next to it to
## start the road, then grow the road from its open end by playing cards from
## the hand. The hand UI is a placeholder until cards get real art.

signal road_changed

@export var map: MapGenerator
@export var selector: HexSelector
@export var road_color: Color = Color(0.82, 0.72, 0.52)
@export var preview_color: Color = Color(1.0, 1.0, 1.0, 0.5)
@export var camp_color: Color = Color(0.35, 0.55, 0.9)
@export var spawn_color: Color = Color(0.85, 0.25, 0.2)
## Width of the road ribbon, as a fraction of hex_size.
@export_range(0.05, 1.0) var road_width: float = 0.35
## How far the road floats above the terrain top, to avoid flickering.
@export var road_lift: float = 0.02

@export_category("Hand")
@export_range(1, 10) var hand_size: int = 4
## Cards drawn each time one is played. The hand never grows past hand_size.
@export_range(1, 5) var draws_per_play: int = 1
## How likely each piece is drawn, relative to the others.
@export var piece_weights: Dictionary[RoadNetwork.Piece, float] = {
	RoadNetwork.Piece.STRAIGHT: 3.0,
	RoadNetwork.Piece.GENTLE_LEFT: 3.0,
	RoadNetwork.Piece.GENTLE_RIGHT: 3.0,
	RoadNetwork.Piece.SHARP_LEFT: 1.5,
	RoadNetwork.Piece.SHARP_RIGHT: 1.5,
}
## Fixed seed for the draws, for testing. 0 draws differently every run.
@export var hand_seed: int = 0

const PIECE_LABELS: Dictionary[int, String] = {
	RoadNetwork.Piece.SHARP_LEFT: "Sharp left",
	RoadNetwork.Piece.GENTLE_LEFT: "Left",
	RoadNetwork.Piece.STRAIGHT: "Straight",
	RoadNetwork.Piece.GENTLE_RIGHT: "Right",
	RoadNetwork.Piece.SHARP_RIGHT: "Sharp right",
}

var network: RoadNetwork
var hand: RoadHand
## Off while a wave runs: no cards can be played and the road cannot change.
var building_enabled := true:
	set(value):
		building_enabled = value
		if is_node_ready():
			_refresh()

var _road: MeshInstance3D
var _preview: MeshInstance3D
var _camp_marker: MeshInstance3D
var _spawn_markers: Node3D
var _card_row: HBoxContainer
var _redraw_button: Button
var _undo_button: Button
var _hint: Label


func _ready() -> void:
	selector.hex_selected.connect(_on_hex_selected)
	_road = _make_mesh_instance("Road", road_color)
	_preview = _make_mesh_instance("RoadPreview", preview_color)
	_preview.visible = false
	_camp_marker = _make_mesh_instance("CampMarker", camp_color)
	_spawn_markers = Node3D.new()
	_spawn_markers.name = "SpawnMarkers"
	add_child(_spawn_markers)
	var weights: Dictionary[int, float] = {}
	for piece: int in piece_weights:
		weights[piece] = piece_weights[piece]
	hand = RoadHand.new(hand_size, draws_per_play, weights, hand_seed)
	_build_hand_ui()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_undo"):
		_undo()
		get_viewport().set_input_as_handled()


## The road for the map's current grid. A regenerated map starts a new road.
func _network() -> RoadNetwork:
	if network == null or network.grid != map.grid:
		network = RoadNetwork.new(map.grid)
	return network


func _on_hex_selected(hex: Vector2i) -> void:
	if not building_enabled:
		return
	var road := _network()
	if not road.has_camp():
		road.set_camp(hex)
	elif not road.has_road():
		road.start_road(hex)
	else:
		return
	_refresh()


## Plays the card at `index` in the hand: places its piece at the open end.
func _play_card(index: int) -> void:
	if not building_enabled:
		return
	var road := _network()
	var ends := road.open_ends()
	if ends.is_empty() or not road.can_place(ends[0], hand.cards[index]):
		return
	road.place(ends[0], hand.play(index))
	_preview.visible = false
	_refresh()


func _redraw() -> void:
	if not building_enabled:
		return
	hand.redraw()
	_refresh()


## True when the road has an open end but no card in the hand fits there.
func _is_stuck() -> bool:
	var road := _network()
	var ends := road.open_ends()
	if ends.is_empty():
		return false
	for piece in hand.cards:
		if road.can_place(ends[0], piece):
			return false
	return true


func _undo() -> void:
	if building_enabled and _network().undo():
		_preview.visible = false
		_refresh()


func _show_preview(piece: RoadNetwork.Piece) -> void:
	if not building_enabled:
		return
	var road := _network()
	var ends := road.open_ends()
	if ends.is_empty() or not road.can_place(ends[0], piece):
		return
	_preview.mesh = RoadMesh.build(map.grid, [[ends[0], road.target_of(ends[0], piece)]],
			_width(), road_lift * 2.0)
	_preview.global_transform = map.global_transform
	_preview.visible = true


## Rebuilds the road's look and the hand. Call it after something else
## changes what the road may do, such as a tower blocking a cell.
func refresh() -> void:
	_refresh()


func _refresh() -> void:
	var road := _network()
	var segments: Array = []
	for hex in road.road_cells():
		segments.append([road.get_cell(hex).previous, hex])
	_road.mesh = RoadMesh.build(map.grid, segments, _width(), road_lift)
	_road.global_transform = map.global_transform

	_camp_marker.visible = road.has_camp()
	if road.has_camp():
		_camp_marker.mesh = _marker_mesh(0.45, 0.45, 0.6)
		_camp_marker.global_transform = map.global_transform * _marker_transform(road.camp)

	for marker in _spawn_markers.get_children():
		marker.queue_free()
	for end in road.open_ends():
		var marker := _make_mesh_instance("Spawn", spawn_color, _spawn_markers)
		marker.mesh = _marker_mesh(0.0, 0.3, 0.6)
		marker.global_transform = map.global_transform * _marker_transform(end)

	_refresh_hand_ui()
	_undo_button.disabled = not building_enabled or not road.has_camp()
	if not building_enabled:
		_hint.text = "Wave in progress: the road is locked."
	elif not road.has_camp():
		_hint.text = "Click a land hex to place the camp."
	elif not road.has_road():
		_hint.text = "Click a hex next to the camp to start the road."
	elif _is_stuck():
		_hint.text = "No card fits at the road's end. Redraw the hand."
	else:
		_hint.text = "Play a card to grow the road from its end (red). Hover a card to preview it."
	road_changed.emit()


func _width() -> float:
	return road_width * map.grid.hex_size


## A marker standing on a hex, in map space.
func _marker_transform(hex: Vector2i) -> Transform3D:
	var spot := map.grid.axial_to_world(hex)
	spot.y = map.grid.level_to_y(map.grid.get_height(hex)) + 0.3 * map.grid.hex_size
	return Transform3D(Basis(), spot)


func _marker_mesh(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	var size := map.grid.hex_size
	mesh.top_radius = top * size
	mesh.bottom_radius = bottom * size
	mesh.height = height * size
	return mesh


func _make_mesh_instance(instance_name: String, color: Color,
		parent: Node = self) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = instance_name
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	instance.material_override = material
	parent.add_child(instance)
	return instance


## Placeholder hand UI: a row of card buttons, plus redraw and undo.
func _build_hand_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HandUI"
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(box)

	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_card_row = HBoxContainer.new()
	row.add_child(_card_row)
	_redraw_button = Button.new()
	_redraw_button.text = "Redraw"
	_redraw_button.pressed.connect(_redraw)
	row.add_child(_redraw_button)
	_undo_button = Button.new()
	_undo_button.text = "Undo (debug)"
	_undo_button.pressed.connect(_undo)
	row.add_child(_undo_button)


## One button per card in the hand, rebuilt whenever the hand changes.
func _refresh_hand_ui() -> void:
	for button in _card_row.get_children():
		button.queue_free()
	var road := _network()
	var ends := road.open_ends()
	for index in hand.cards.size():
		var piece := hand.cards[index]
		var button := Button.new()
		button.text = PIECE_LABELS[piece]
		button.custom_minimum_size = Vector2(96, 64)
		button.disabled = not building_enabled or ends.is_empty() \
				or not road.can_place(ends[0], piece)
		button.pressed.connect(_play_card.bind(index))
		button.mouse_entered.connect(_show_preview.bind(piece))
		button.mouse_exited.connect(func() -> void: _preview.visible = false)
		_card_row.add_child(button)
	_redraw_button.disabled = not building_enabled or not _is_stuck()
