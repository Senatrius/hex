class_name RoadBuilder
extends Node3D
## Builds the road. Click a land hex to set the camp, click a hex next to it to
## start the road, then grow the road from its open end by playing cards from
## the hand. Hovering a card previews its piece at the road's end; the mouse
## wheel (over the card) or R flips it to turn the other way. At least one
## piece must be played between waves, unless no card fits. The hand UI is a
## placeholder until cards get real art.

signal road_changed

@export var map: MapGenerator
@export var selector: HexSelector
@export var road_color: Color = Color(0.82, 0.72, 0.52)
## Ladders up and down cliffs (rungs are drawn a little darker).
@export var ladder_color: Color = Color(0.55, 0.36, 0.2)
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
## The pieces cards are drawn from. Each piece's weight sets how often.
@export var pieces: Array[RoadPiece] = [
	preload("res://resources/road_pieces/straight.tres"),
	preload("res://resources/road_pieces/gentle_turn.tres"),
	preload("res://resources/road_pieces/sharp_turn.tres"),
	preload("res://resources/road_pieces/long_straight.tres"),
	preload("res://resources/road_pieces/s_bend.tres"),
	preload("res://resources/road_pieces/curve.tres"),
	preload("res://resources/road_pieces/zigzag.tres"),
	preload("res://resources/road_pieces/u_turn.tres"),
	preload("res://resources/road_pieces/ladder.tres"),
]
## Fixed seed for the draws, for testing. 0 draws differently every run.
@export var hand_seed: int = 0

## Input action that flips the hovered card to turn the other way. Added with
## R if the project does not define it.
const FLIP_ACTION := &"flip_piece"

var network: RoadNetwork
var hand: RoadHand
## Off while a wave runs: no cards can be played and the road cannot change.
var building_enabled := true:
	set(value):
		if value and not building_enabled and network != null:
			# A new break between waves: a piece must be played in it.
			_additions_at_break = network.addition_count()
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
## Which of its variants (RoadPiece.variants()) each card in the hand is shown
## and played as, by card index.
var _card_variants: Array[int] = []
## The card under the mouse, or -1.
var _hovered_card := -1
## The road's addition count when this break between waves began (or when the
## road started). The next wave may start once the road has grown past it.
var _additions_at_break := 0


func _ready() -> void:
	selector.hex_selected.connect(_on_hex_selected)
	_road = _make_mesh_instance("Road", Color.WHITE)
	# The road mesh's vertex colours carry road_color and ladder_color.
	var road_material := _road.material_override as StandardMaterial3D
	road_material.vertex_color_use_as_albedo = true
	road_material.vertex_color_is_srgb = true
	_preview = _make_mesh_instance("RoadPreview", preview_color)
	_preview.visible = false
	_camp_marker = _make_mesh_instance("CampMarker", camp_color)
	_spawn_markers = Node3D.new()
	_spawn_markers.name = "SpawnMarkers"
	add_child(_spawn_markers)
	if not InputMap.has_action(FLIP_ACTION):
		InputMap.add_action(FLIP_ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_R
		InputMap.action_add_event(FLIP_ACTION, key)
	hand = RoadHand.new(hand_size, draws_per_play, pieces, hand_seed)
	_build_hand_ui()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_undo"):
		_undo()
		get_viewport().set_input_as_handled()
	elif _hovered_card >= 0 and event.is_action_pressed(FLIP_ACTION):
		_flip_card(_hovered_card, 1)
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
		if road.start_road(hex):
			# The first wave also needs a piece played.
			_additions_at_break = road.addition_count()
	else:
		return
	_refresh()


## Whether a piece has been played since the last wave (or the road started),
## or no card fits so none can be. The next wave waits for this.
func has_played_this_break() -> bool:
	var road := _network()
	return road.addition_count() > _additions_at_break or _is_stuck()


## Plays the card at `index` in the hand, as the variant it is shown as: lays
## its piece at the open end.
func _play_card(index: int) -> void:
	if not building_enabled:
		return
	var road := _network()
	var ends := road.open_ends()
	var turns := _card_turns(index)
	var climbs := hand.cards[index].crosses_cliffs
	if ends.is_empty() or not road.can_place(ends[0], turns, climbs):
		return
	hand.play(index)
	_card_variants.remove_at(index)
	road.place(ends[0], turns, climbs)
	_hovered_card = -1
	_preview.visible = false
	_reset_variants()
	_refresh()


func _redraw() -> void:
	if not building_enabled:
		return
	hand.redraw()
	_card_variants.clear()
	_reset_variants()
	_refresh()


## True when the road has an open end but no card in the hand fits there,
## whichever way it is flipped.
func _is_stuck() -> bool:
	var road := _network()
	if road.open_ends().is_empty():
		return false
	for index in hand.cards.size():
		if not _fitting_variants(index).is_empty():
			return false
	return true


func _undo() -> void:
	var road := _network()
	if building_enabled and road.undo():
		# Taking a piece back and laying another counts as playing one.
		_additions_at_break = mini(_additions_at_break, road.addition_count())
		_preview.visible = false
		_reset_variants()
		_refresh()


## The turns card `index` is played with: its current variant.
func _card_turns(index: int) -> Array[int]:
	var variants := hand.cards[index].variants()
	var turns: Array[int] = []
	turns.assign(variants[clampi(_card_variants[index], 0, variants.size() - 1)])
	return turns


## The variants of card `index` that fit at the road's open end.
func _fitting_variants(index: int) -> Array[int]:
	var fitting: Array[int] = []
	var road := _network()
	var ends := road.open_ends()
	if ends.is_empty():
		return fitting
	var variants := hand.cards[index].variants()
	for variant in variants.size():
		var turns: Array[int] = []
		turns.assign(variants[variant])
		if road.can_place(ends[0], turns, hand.cards[index].crosses_cliffs):
			fitting.append(variant)
	return fitting


## Shows every card as its first variant that fits (the one it was shown as,
## if that still fits).
func _reset_variants() -> void:
	_card_variants.resize(hand.cards.size())
	for index in hand.cards.size():
		var fitting := _fitting_variants(index)
		if not fitting.is_empty() and not fitting.has(_card_variants[index]):
			_card_variants[index] = fitting[0]


## Turns card `index` to its next (step 1) or previous (step -1) variant that
## fits. Variants that don't fit are skipped, so every preview can be played.
func _flip_card(index: int, step: int) -> void:
	if not building_enabled:
		return
	var fitting := _fitting_variants(index)
	if fitting.size() < 2:
		return
	var at := maxi(fitting.find(_card_variants[index]), 0)
	_card_variants[index] = fitting[posmod(at + step, fitting.size())]
	_show_preview(index)


func _show_preview(index: int) -> void:
	_hovered_card = index
	_preview.visible = false
	if not building_enabled:
		return
	var road := _network()
	var ends := road.open_ends()
	var turns := _card_turns(index)
	if ends.is_empty() or not road.can_place(ends[0], turns, hand.cards[index].crosses_cliffs):
		return
	var segments: Array = []
	var previous := ends[0]
	for hex in road.piece_cells(ends[0], turns):
		segments.append([previous, hex])
		previous = hex
	_preview.mesh = RoadMesh.build(map.grid, segments, _width(), road_lift * 2.0)
	_preview.global_transform = map.global_transform
	_preview.visible = true


func _hide_preview(index: int) -> void:
	if _hovered_card == index:
		_hovered_card = -1
	_preview.visible = false


## Rebuilds the road's look and the hand. Call it after something else
## changes what the road may do, such as a tower blocking a cell.
func refresh() -> void:
	_refresh()


func _refresh() -> void:
	var road := _network()
	_reset_variants()
	var segments: Array = []
	for hex in road.road_cells():
		segments.append([road.get_cell(hex).previous, hex])
	_road.mesh = RoadMesh.build(map.grid, segments, _width(), road_lift, road_color, ladder_color)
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
		_hint.text = "No card fits at the road's end. Redraw the hand, or undo a piece."
	elif not has_played_this_break():
		_hint.text = "Play at least one card before the next wave. Hover to preview, scroll or R to flip."
	else:
		_hint.text = "Play a card to grow the road from its end (red). Hover to preview, scroll or R to flip."
	road_changed.emit()


func _width() -> float:
	return road_width * map.grid.hex_size


## A marker standing on a hex, in map space.
func _marker_transform(hex: Vector2i) -> Transform3D:
	var spot := map.grid.axial_to_world(hex)
	spot.y = map.grid.surface_y(Vector2(spot.x, spot.z), map.grid.get_height(hex)) \
			+ 0.3 * map.grid.hex_size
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
	for index in hand.cards.size():
		var piece := hand.cards[index]
		var fitting := _fitting_variants(index)
		var button := Button.new()
		button.text = "%s\n%s" % [piece.display_name, "climbs cliffs" if piece.crosses_cliffs
				else "%d cell%s" % [piece.length(), "" if piece.length() == 1 else "s"]]
		button.custom_minimum_size = Vector2(96, 64)
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = not building_enabled or fitting.is_empty()
		button.pressed.connect(_play_card.bind(index))
		button.mouse_entered.connect(_show_preview.bind(index))
		button.mouse_exited.connect(_hide_preview.bind(index))
		# Buttons stop mouse events, so the wheel over a card flips it here
		# and never reaches the camera.
		button.gui_input.connect(func(event: InputEvent) -> void:
			var wheel := event as InputEventMouseButton
			if wheel == null or not wheel.pressed:
				return
			if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_flip_card(index, 1)
				button.accept_event()
			elif wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
				_flip_card(index, -1)
				button.accept_event())
		_card_row.add_child(button)
	if _hovered_card >= hand.cards.size():
		_hovered_card = -1
	_redraw_button.disabled = not building_enabled or not _is_stuck()
