class_name RoadBuilder
extends Node3D

signal preview_changed
signal road_changed
signal road_skipped
signal card_held_changed(holding: bool)

const HELPS_SIZE := 0.9

enum Outlook {
	OPEN,
	BRIDGE,
	LADDER,
	BRIDGE_OR_LADDER,
	DEAD,
}

const ROAD_VERGE := 0.1
const MAP_WIDTH := 0.34

@export var map: MapGenerator
@export var selector: HexSelector
@export var treasury: Treasury
## How the road looks (see RoadStyle). An island can bring its own.
@export var road_style: RoadStyle = preload("res://resources/road_styles/default.tres")
## How round the road's turns are: 0 turns sharply at a cell's centre, 1
## curves across the whole cell. Enemies walk the same curves.
@export_range(0.0, 1.0, 0.01) var road_bend: float = 0.7
@export var preview_color: Color = Color(1.0, 1.0, 1.0, 0.5)
## Outlines of the cells a held card would fill, when it fits.
@export var valid_color: Color = Color(0.4, 1.0, 0.5, 0.8)
## Outlines where a held card fits, but the road couldn't go on after it.
@export var dead_end_color: Color = Color(1.0, 0.65, 0.2, 0.9)
## Outlines where a held card can't go.
@export var invalid_color: Color = Color(1.0, 0.35, 0.3, 0.8)
## Outlines of the cells open ends point at, while a card is held.
@export var exit_color: Color = Color(1.0, 1.0, 1.0, 0.45)
@export var camp_color: Color = Color(0.35, 0.55, 0.9)
@export var spawn_color: Color = Color(0.85, 0.25, 0.2)
## Width of the road, as a fraction of hex_size.
@export_range(0.05, 1.0) var road_width: float = 0.24
## How far the road floats above the terrain top, to avoid flickering.
@export var road_lift: float = 0.02
## Width of cell outlines, as a fraction of hex_size.
@export_range(0.01, 0.5) var outline_width: float = 0.06

@export_category("Hand")
@export_range(1, 10) var hand_size: int = 4
## The most pieces that can be laid before each wave, and before the first one.
## 0: as many as the player likes.
@export_range(0, 20) var pieces_per_wave: int = 3
@export_range(0, 20) var pieces_before_first_wave: int = 5
## The card that is always there, next to the hand.
@export var basic_piece: RoadPiece = preload("res://resources/road_pieces/road.tres")
## The pieces cards are drawn from. Each piece's weight sets how often.
@export var pieces: Array[RoadPiece] = [
	preload("res://resources/road_pieces/long_straight.tres"),
	preload("res://resources/road_pieces/s_bend.tres"),
	preload("res://resources/road_pieces/curve.tres"),
	preload("res://resources/road_pieces/zigzag.tres"),
	preload("res://resources/road_pieces/u_turn.tres"),
	preload("res://resources/road_pieces/ladder.tres"),
	preload("res://resources/road_pieces/ladder_turn.tres"),
	preload("res://resources/road_pieces/long_ladder.tres"),
	preload("res://resources/road_pieces/fork.tres"),
	preload("res://resources/road_pieces/side_branch.tres"),
	preload("res://resources/road_pieces/bridge.tres"),
	preload("res://resources/road_pieces/long_bridge.tres"),
	preload("res://resources/road_pieces/bridge_turn.tres"),
	preload("res://resources/road_pieces/curved_bridge.tres"),
]
## Fixed seed for the draws, for testing. 0 draws differently every run.
@export var hand_seed: int = 0

@export_group("Zoom")
## How big the camp, the markers on open ends and connected sites, and the
## settlements' labels are drawn at each zoom.
@export var camp_scale: ZoomScale = preload("res://resources/zoom_scales/camp.tres")
@export var marker_scale: ZoomScale = preload("res://resources/zoom_scales/spawn_marker.tres")
@export var label_scale: ZoomScale = preload("res://resources/zoom_scales/label.tres")

@export_group("Nudge")
## Help only when more than this share of the open ends need a special card.
@export_range(0.0, 1.0, 0.05) var nudge_share: float = 0.5
## The chance a draw is helped, at first.
@export_range(0.0, 1.0, 0.05) var nudge_chance: float = 0.3
## How much the chance rises after each draw that wasn't helped (it starts
## over once one is).
@export_range(0.0, 1.0, 0.05) var nudge_step: float = 0.3


var balance: GameBalance = GameBalance.usual()
var network: RoadNetwork
var hand: RoadHand
var building_enabled := true:
	set(value):
		if value and not building_enabled and network != null:
			_additions_at_break = network.addition_count()
			_free_tear_backs_left = free_tear_backs
			_discards = 0
			_is_skipped = false
		building_enabled = value
		if not value:
			drop_card()
		if is_node_ready():
			_refresh()
var held_card := -1
var free_tear_backs := 0
var planned_hexes: Array[Vector2i] = []

var _road: MeshInstance3D
var _props: Node3D
var _road_key := 0
var _preview: MeshInstance3D
var _outlines: MeshInstance3D
var _exit_outlines: MeshInstance3D
var _camp_marker: MeshInstance3D
var _spawn_markers: Node3D
var _camp_scaler: ZoomScaler
var _marker_scaler: ZoomScaler
var _label_scaler: ZoomScaler
var _site_flags: Node3D
var _base_hint := ""
var _card_row: HBoxContainer
var _pieces_label: Label
var _redraw_button: Button
var _skip_button: Button
var _discard_button: Button
var _tear_back_button: Button
var _hint: Label
var _way := 0
var _additions_at_break := 0
var _played: Array[RoadPiece] = []
var _free_tear_backs_left := 0
var _discards := 0
var _is_skipped := false
var _right_click := HeldInput.new()


func _ready() -> void:
	selector.hex_selected.connect(_on_hex_selected)
	selector.hex_hovered.connect(func(_hex: Vector2i) -> void: _update_preview())
	_road = _make_mesh_instance("Road", null)
	if map.map_data != null:
		map.map_data.cells_changed.connect(_on_terrain_changed)
	_preview = _make_mesh_instance("RoadPreview", MarkMaterial.new(preview_color))
	_preview.visible = false
	_outlines = _make_mesh_instance("PieceOutlines", MarkMaterial.new(valid_color))
	_outlines.visible = false
	_exit_outlines = _make_mesh_instance("ExitOutlines", MarkMaterial.new(exit_color))
	_exit_outlines.visible = false
	for shown: MeshInstance3D in [_preview, _outlines, _exit_outlines]:
		shown.layers |= ZoomScale.MAP_LAYER
	_camp_marker = _make_mesh_instance("CampMarker", _matte(camp_color))
	_spawn_markers = Node3D.new()
	_spawn_markers.name = "SpawnMarkers"
	add_child(_spawn_markers)
	_site_flags = Node3D.new()
	_site_flags.name = "SiteFlags"
	add_child(_site_flags)
	_camp_scaler = ZoomScaler.new(camp_scale)
	_marker_scaler = ZoomScaler.new(marker_scale)
	_label_scaler = ZoomScaler.new(label_scale)
	for scaler: ZoomScaler in [_camp_scaler, _marker_scaler, _label_scaler]:
		add_child(scaler)
	map.sites_changed.connect(_refresh)
	treasury.gold_changed.connect(func(_gold: int) -> void:
		_update_tear_back_button()
		_update_discard_button())
	hand = RoadHand.new(hand_size, basic_piece, pieces.duplicate(), hand_seed)
	hand.helpful = helpful_pieces
	hand.nudge_chance = nudge_chance
	hand.nudge_step = nudge_step
	_build_hand_ui()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_undo"):
		tear_back()
		get_viewport().set_input_as_handled()
		return
	var right_clicked := _right_click.ended_by(event)
	if not is_holding():
		return
	var turn := HeldInput.turn_from(event)
	if turn != 0:
		_flip(turn)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"discard_card"):
		discard_held()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or right_clicked:
		drop_card()
		get_viewport().set_input_as_handled()


func is_holding() -> bool:
	return held_card >= 0


func hold_card(index: int) -> void:
	if not building_enabled or index == held_card or index < 0 or index >= hand.count() \
			or not may_lay_more():
		drop_card()
		return
	held_card = index
	_way = 0
	card_held_changed.emit(true)
	_refresh()


func drop_card() -> void:
	if held_card < 0:
		return
	held_card = -1
	card_held_changed.emit(false)
	if is_node_ready():
		_refresh()


func has_played_this_break() -> bool:
	var road := _network()
	return _is_skipped or road.addition_count() > _additions_at_break or _is_stuck()


func pieces_allowed() -> int:
	var is_first := _additions_at_break <= RoadNetwork.FIRST_PIECE
	return pieces_before_first_wave if is_first else pieces_per_wave


func pieces_laid() -> int:
	return _network().addition_count() - _additions_at_break


func may_lay_more() -> bool:
	return not _is_skipped and (pieces_allowed() == 0 or pieces_laid() < pieces_allowed())


func refresh() -> void:
	_refresh()


func _network() -> RoadNetwork:
	if network == null or network.grid != map.grid:
		network = RoadNetwork.new(map.grid)
		_played.clear()
	network.bend = road_bend
	network.site_cells = map.site_cells
	network.sites = map.sites
	for hex in map.landmarks:
		network.blocked[hex] = true
	for region in map.map_regions:
		if region.definition.is_barrier:
			for hex in region.cells:
				network.blocked[hex] = true
				if not map.landmarks.has(hex):
					network.spannable[hex] = true
	return network


func _on_hex_selected(hex: Vector2i) -> void:
	if not building_enabled:
		return
	var road := _network()
	if is_holding():
		_play_held(hex)
		return
	if not road.has_camp():
		road.set_camp(hex)
	elif not road.has_road():
		if road.start_road(hex):
			_additions_at_break = road.addition_count()
	else:
		return
	_refresh()


func _play_held(hex: Vector2i) -> void:
	var road := _network()
	var exit := road.exit_onto(hex)
	if exit == null or not may_lay_more():
		return
	var piece := hand.piece_at(held_card)
	var way := _held_way(exit)
	if not road.can_place(exit, way):
		return
	road.place(exit, way)
	_played.append(hand.play(held_card))
	_way = 0
	if piece != hand.basic or not may_lay_more():
		held_card = -1
		card_held_changed.emit(false)
	_refresh()


func _fitting_ways(index: int, exit: RoadNetwork.Exit) -> Array[int]:
	var fitting: Array[int] = []
	var piece := hand.piece_at(index)
	var ways := piece.variants()
	for way in ways.size():
		if _network().can_place(exit, ways[way]):
			fitting.append(way)
	return fitting


func _fits_anywhere(index: int) -> bool:
	return _network().attach_exits().any(func(exit: RoadNetwork.Exit) -> bool:
		return _fits_at(hand.piece_at(index), exit))


func _held_way(exit: RoadNetwork.Exit) -> RoadPiece.Way:
	var ways := hand.piece_at(held_card).variants()
	if exit != null:
		var fitting := _fitting_ways(held_card, exit)
		if not fitting.is_empty() and not fitting.has(_way):
			_way = fitting[0]
	return ways[clampi(_way, 0, ways.size() - 1)]


func _flip(step: int) -> void:
	var ways := hand.piece_at(held_card).variants()
	var exit := _network().exit_onto(selector.hovered_hex)
	var choices: Array[int] = []
	if exit != null:
		choices = _fitting_ways(held_card, exit)
	if choices.size() < 2:
		choices.clear()
		for way in ways.size():
			choices.append(way)
	var at := maxi(choices.find(_way), 0)
	_way = choices[posmod(at + step, choices.size())]
	_update_preview()


func _redraw() -> void:
	if not building_enabled:
		return
	drop_card()
	hand.redraw()
	_refresh()


func can_skip_road() -> bool:
	return building_enabled and not _is_skipped and pieces_laid() == 0 \
			and _additions_at_break > RoadNetwork.FIRST_PIECE \
			and not _network().attach_exits().is_empty()


func skip_road() -> bool:
	if not can_skip_road():
		return false
	_is_skipped = true
	drop_card()
	hand.redraw()
	treasury.earn(balance.skip_gold)
	_refresh()
	road_skipped.emit()
	return true


func discard_price() -> int:
	return balance.discard_cost * (1 << mini(_discards, 16))


func can_discard() -> bool:
	return building_enabled and is_holding() and held_card < hand.cards.size() \
			and treasury.can_afford(discard_price())


func discard_held() -> bool:
	if not can_discard():
		return false
	treasury.spend(discard_price())
	var index := held_card
	_discards += 1
	drop_card()
	hand.discard(index)
	_refresh()
	return true


func outlook_of(exit: RoadNetwork.Exit) -> Outlook:
	var by_bridge := false
	var by_ladder := false
	for piece in _all_pieces():
		if _fits_at(piece, exit):
			if not is_special(piece):
				return Outlook.OPEN
			by_bridge = by_bridge or piece.bridge
			by_ladder = by_ladder or piece.crosses_cliffs
	if by_bridge and by_ladder:
		return Outlook.BRIDGE_OR_LADDER
	if by_bridge:
		return Outlook.BRIDGE
	return Outlook.LADDER if by_ladder else Outlook.DEAD


func _outlooks_after(exit: RoadNetwork.Exit, way: RoadPiece.Way) -> Array[Outlook]:
	var road := _network()
	var before := road.open_exits().size()
	var outlooks: Array[Outlook] = []
	if road.place(exit, way).is_empty():
		return outlooks
	var laid := road.nodes()[-1]
	for end in road.open_exits():
		if end.node == laid:
			outlooks.append(outlook_of(end))
	road.undo()
	assert(road.open_exits().size() == before)
	return outlooks


func _describe_outlooks(outlooks: Array[Outlook]) -> String:
	var from := "From there" if outlooks.size() == 1 else "From one of its ends"
	if outlooks.has(Outlook.DEAD):
		return "%s the road can't go on, with any card: a dead end." % from
	for kind: Outlook in [Outlook.BRIDGE_OR_LADDER, Outlook.BRIDGE, Outlook.LADDER]:
		if outlooks.has(kind):
			var needed: String = {
				Outlook.BRIDGE_OR_LADDER: "a bridge or a ladder",
				Outlook.BRIDGE: "a bridge",
				Outlook.LADDER: "a ladder",
			}[kind]
			return "%s the road can only go on with %s." % [from, needed]
	return ""


func _is_dead() -> bool:
	return _network().attach_exits().all(func(exit: RoadNetwork.Exit) -> bool:
		return outlook_of(exit) == Outlook.DEAD)


func _all_pieces() -> Array[RoadPiece]:
	var all: Array[RoadPiece] = [basic_piece]
	all.append_array(pieces if hand == null else hand.pieces)
	return all


func helpful_pieces(held: Array[RoadPiece]) -> Array[RoadPiece]:
	var helping: Array[RoadPiece] = []
	if network == null or not network.has_road():
		return helping
	var ends := network.open_exits()
	var needy: Array[RoadNetwork.Exit] = []
	var all := _all_pieces()
	for exit in ends:
		if not all.any(func(piece: RoadPiece) -> bool:
				return not is_special(piece) and _fits_at(piece, exit)) \
				and all.any(func(piece: RoadPiece) -> bool:
				return is_special(piece) and _fits_at(piece, exit)):
			needy.append(exit)
	if ends.is_empty() or needy.size() <= nudge_share * ends.size():
		return helping
	for piece in held:
		for exit in needy:
			if _fits_at(piece, exit):
				return helping
	for piece in all:
		if is_special(piece) and not helping.has(piece) \
				and needy.any(func(exit: RoadNetwork.Exit) -> bool: return _fits_at(piece, exit)):
			helping.append(piece)
	return helping


static func is_special(piece: RoadPiece) -> bool:
	return piece.bridge or piece.crosses_cliffs


func _fits_at(piece: RoadPiece, exit: RoadNetwork.Exit) -> bool:
	for way in piece.variants():
		if network.can_place(exit, way):
			return true
	return false


func _is_stuck() -> bool:
	var road := _network()
	if road.attach_exits().is_empty():
		return road.has_road()
	for index in hand.count():
		if _fits_anywhere(index):
			return false
	return true


func can_tear_back() -> bool:
	return building_enabled and not _is_skipped and _network().can_take_back() \
			and treasury.can_afford(tear_back_price())


func tear_back_price() -> int:
	return 0 if _free_tear_backs_left > 0 else balance.tear_back_cost


func add_free_tear_backs(count: int) -> void:
	free_tear_backs = maxi(free_tear_backs + count, 0)
	_free_tear_backs_left = maxi(_free_tear_backs_left + count, 0)
	_refresh()


func tear_back() -> bool:
	if not can_tear_back():
		return false
	treasury.spend(tear_back_price())
	if _free_tear_backs_left > 0:
		_free_tear_backs_left -= 1
	_network().take_back()
	hand.give_back(_played.pop_back())
	_additions_at_break = mini(_additions_at_break, network.addition_count())
	drop_card()
	_refresh()
	return true


func _update_preview() -> void:
	_show_held()
	preview_changed.emit()


func _show_held() -> void:
	planned_hexes.clear()
	_preview.visible = false
	_outlines.visible = false
	_hint.text = _base_hint
	if not is_holding() or not building_enabled:
		return
	var hex := selector.hovered_hex
	if hex == HexGrid.NO_HEX:
		return
	var road := _network()
	var exit := road.exit_onto(hex)
	var cells: Array[Vector2i] = [hex]
	var outlined: Array[Vector2i] = [hex]
	var fits := false
	var is_dead_end := false
	if exit != null:
		var way := _held_way(exit)
		cells = road.piece_cells(exit, way)
		outlined = cells.duplicate()
		var planned := road.plan(exit, way)
		fits = not planned.is_empty()
		if road.closes_last_end(exit, way):
			_hint.text = "That would close the road's last open end: enemies need somewhere to come from."
		elif road.strands(exit, way):
			_hint.text = "A bridge over a gap must reach the other side: its last cell has to land on the ground."
		if fits:
			planned_hexes.assign(cells)
			var outlooks := _outlooks_after(exit, way)
			is_dead_end = outlooks.has(Outlook.DEAD)
			var warning := _describe_outlooks(outlooks)
			if not warning.is_empty():
				_hint.text = warning
			var segments: Array = []
			var previous: RoadSpot = exit.node
			for cell in planned:
				segments.append([previous, cell])
				previous = cell
			var stubs: Array = []
			for direction in road.piece_exits(exit, way):
				var into_site := road.site_cells.has(cells[-1] + HexGrid.DIRECTIONS[direction])
				stubs.append([planned[-1], direction, into_site])
			var width := lerpf(_width(), MAP_WIDTH * map.grid.hex_size, ZoomScale.map_blend)
			_preview.mesh = RoadMesh.build_tiled(map.grid, segments, stubs, road_style,
					road.bend, width, road_lift * 2.0)
			_preview.global_transform = map.global_transform
		_preview.visible = fits
	(_outlines.material_override as MarkMaterial).color = \
			invalid_color if not fits else (dead_end_color if is_dead_end else valid_color)
	_outlines.mesh = HexBand.mesh(map.grid, outlined, outline_width, road_lift * 3.0)
	_outlines.global_transform = map.global_transform
	_outlines.visible = true


func road_lines() -> Array:
	var road := _network()
	var segments: Array = []
	for cell in road.nodes():
		segments.append([cell.previous, cell])
	var stubs: Array = []
	for exit in road.open_exits():
		stubs.append([exit.node, exit.direction])
	for exit in road.site_exits():
		stubs.append([exit.node, exit.direction, true])
	return [segments, stubs]


func refresh_outlines() -> void:
	_update_exit_outlines(_network())
	_update_preview()


func _update_exit_outlines(road: RoadNetwork) -> void:
	var attach := road.attach_exits()
	_exit_outlines.visible = is_holding() and building_enabled and not attach.is_empty()
	if not _exit_outlines.visible:
		return
	var targets: Array[Vector2i] = []
	for exit in attach:
		if map.grid.has_hex(exit.target):
			targets.append(exit.target)
	_exit_outlines.mesh = HexBand.mesh(map.grid, targets, outline_width, road_lift * 3.0)
	_exit_outlines.global_transform = map.global_transform


func _refresh() -> void:
	var road := _network()
	if held_card >= hand.count():
		held_card = -1
	var exits := road.open_exits()
	var lines := road_lines()
	_update_road(road, lines[0], lines[1])

	_camp_marker.visible = road.has_camp()
	if road.has_camp():
		_camp_marker.mesh = _marker_mesh(0.45, 0.45, 0.6)
		_camp_marker.global_transform = map.global_transform * _marker_transform(road.camp)
		_camp_scaler.track(_camp_marker, _foot_of(_camp_marker, 0.3))

	for marker in _spawn_markers.get_children():
		marker.queue_free()
	var spawn_cells: Array[RoadSpot] = []
	for exit in exits:
		if not spawn_cells.has(exit.node):
			spawn_cells.append(exit.node)
	for cell in spawn_cells:
		var marker := _make_mesh_instance("Spawn", _matte(spawn_color), _spawn_markers)
		marker.mesh = _marker_mesh(0.0, 0.3, 0.6)
		marker.global_transform = map.global_transform * _spot_transform(cell)
		_marker_scaler.track(marker, _foot_of(marker, 0.3))

	for flag in _site_flags.get_children():
		flag.queue_free()
	var connected := road.connected_sites()
	for site in map.sites:
		if connected.has(site.index):
			var ours := not site.is_settlement() or road.captured.has(site.index)
			var flag := _make_mesh_instance("Flag", _matte(camp_color if ours else spawn_color), _site_flags)
			flag.mesh = _flag_mesh()
			flag.global_transform = map.global_transform * Transform3D(Basis(), _flag_spot(site))
			_marker_scaler.track(flag, flag.position)
		if site.is_settlement():
			_add_site_label(site, road.captured.has(site.index))

	_update_exit_outlines(road)

	_refresh_hand_ui()
	if not building_enabled:
		_base_hint = "Wave in progress: the road is locked."
	elif not road.has_camp():
		_base_hint = "Click a land hex to place the camp."
	elif not road.has_road():
		_base_hint = "Click a hex next to the camp to start the road."
	elif _is_skipped:
		_base_hint = "Road skipped. This is your hand for after the wave."
	elif not may_lay_more():
		_base_hint = "That is all the road for this wave. Tear a piece back to lay another one instead."
	elif _is_stuck():
		_base_hint = "The road can't go on from any open end, with any card. Tear back the last piece, or start the wave." \
				if _is_dead() else "No card fits at any open end. Redraw the hand, or tear back the last piece."
	elif is_holding():
		_base_hint = "Hover an outlined cell to place it there. Scroll or R to turn, click to lay, right-click to put back."
	elif not has_played_this_break():
		_base_hint = "Play at least one card before the next wave%s. Click a card to pick it up." \
				% (", or skip the road" if can_skip_road() else "")
	elif not road.hostile_sites().is_empty():
		_base_hint = "Click a hostile settlement and press Besiege to fight its garrison, or keep building."
	else:
		_base_hint = "Click a card to pick it up, then lay it on an open end of the road. Point an end into a settlement to connect it, and run it past chests and landmarks."
	_update_preview()
	road_changed.emit()


func _flag_spot(site: MapSite) -> Vector3:
	var heart := site.heart(map.grid)
	var spot := map.grid.axial_to_world(heart)
	if site.feature.town != null:
		var out := Vector2.from_angle(PI / 3.0) * site.feature.town.square_radius * map.grid.hex_size
		spot += Vector3(out.x, 0.0, out.y)
	spot.y = map.grid.surface_y(Vector2(spot.x, spot.z), map.grid.get_height(heart))
	return spot


func _flag_mesh() -> Mesh:
	var size := map.grid.hex_size
	var pole := BoxMesh.new()
	pole.size = Vector3(0.03, 1.5, 0.03) * size
	var st := SurfaceTool.new()
	st.append_from(pole, 0, Transform3D(Basis(), Vector3.UP * 0.75 * size))
	var cloth := PrismMesh.new()
	cloth.size = Vector3(0.34, 0.54, 0.012) * size
	st.append_from(cloth, 0, Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(0.28, 1.31, 0.0) * size))
	return st.commit()


func _add_site_label(site: MapSite, is_captured: bool) -> void:
	var text := "Garrison %d" % site.garrison()
	if not site.note.is_empty():
		text += "\n" + site.note
	if is_captured:
		text = "+%d gold per wave" % site.reward()
		if site.raided_waves > 0:
			text = "Raided for %d wave%s" % [site.raided_waves, "" if site.raided_waves == 1 else "s"]
	if site.is_capital():
		text = "Capital\n" + text
	elif not site.kind_name.is_empty():
		text = "%s\n%s" % [site.kind_name, text]
	var color := camp_color.lightened(0.5) if is_captured else spawn_color.lightened(0.4)
	var label := FloatingText.make(text, color, 1.25 * map.grid.hex_size)
	label.name = "SiteLabel"
	var centre := site.centre(map.grid)
	var level := map.grid.get_height(site.cells[0])
	centre.y = map.grid.surface_y(Vector2(centre.x, centre.z), level) + 0.9 * map.grid.hex_size
	_site_flags.add_child(label)
	label.global_transform = map.global_transform * Transform3D(Basis(), centre)
	_label_scaler.track(label, Vector3.ZERO, ZoomScaler.Mode.LABEL)
	if is_captured or site.helps.is_empty():
		return
	var icons := Sprite3D.new()
	icons.name = "SiteHelps"
	icons.texture = IconRow.of(site.helps)
	icons.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icons.no_depth_test = true
	icons.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icons.pixel_size = label.pixel_size * HELPS_SIZE
	var text_height := text.count("\n") + 1.0
	icons.offset.y = (text_height * label.font_size * 0.7 + IconRow.DISC * 0.5) / HELPS_SIZE
	_site_flags.add_child(icons)
	icons.global_transform = label.global_transform
	_label_scaler.track(icons, Vector3.ZERO, ZoomScaler.Mode.LABEL)


func _foot_of(marker: Node3D, height: float) -> Vector3:
	return marker.position + Vector3.DOWN * height * map.grid.hex_size


func _width() -> float:
	return road_width * map.grid.hex_size


func _update_road(road: RoadNetwork, segments: Array, stubs: Array) -> void:
	var cells: Array = [road_style, road.bend, _width()]
	for segment: Array in segments:
		cells.append([segment[0].hex, segment[0].deck, segment[1].hex, segment[1].deck])
	for stub: Array in stubs:
		cells.append([stub[0].hex, stub[1], stub.size() > 2])
	var key := hash(cells)
	if key == _road_key and _road.mesh != null:
		return
	_road_key = key
	var paths := RoadMesh.cell_paths(map.grid, segments, stubs, road.bend, road.path_cache)
	_clear_scenery(road, paths)
	_road.global_transform = map.global_transform
	_road.mesh = RoadMesh.tile_cells(map.grid, paths, road_style, _width(), road_lift)
	if _props != null:
		_props.queue_free()
	_props = RoadProps.build(map.grid, paths, road_style, _may_have_props.bind(road),
			_width() / road_style.road.get_aabb().size.x)
	add_child(_props)
	_props.global_transform = map.global_transform


func _on_terrain_changed(_indices: PackedInt32Array) -> void:
	if network != null:
		network.forget_paths()
	_road_key = 0
	_refresh()


func _clear_scenery(road: RoadNetwork, cells: Array[RoadMesh.CellPaths]) -> void:
	var cleared := {}
	var gates: Array[Array] = []
	var radius := _width() * 0.5 + ROAD_VERGE * map.grid.hex_size
	for entry in cells:
		if not cleared.has(entry.spot.hex):
			cleared[entry.spot.hex] = []
		for path: Array in entry.paths:
			var line := PackedVector2Array()
			for point: RoadMesh.PathPoint in path:
				line.append(Vector2(point.position.x, point.position.z))
			cleared[entry.spot.hex].append([line, radius])
			var centre := map.grid.axial_to_world(entry.spot.hex)
			var over := line[-1] + (line[-1] - Vector2(centre.x, centre.z)) * 0.1
			var next := map.grid.world_to_axial(Vector3(over.x, 0.0, over.y))
			if next != entry.spot.hex:
				cleared.get_or_add(next, []).append([PackedVector2Array([line[-1]]), radius])
				if map.site_cells.has(next) and not gates.has([entry.spot.hex, next]):
					gates.append([entry.spot.hex, next])
	if road.has_camp():
		var camp := map.grid.axial_to_world(road.camp)
		cleared.get_or_add(road.camp, []).append(
				[PackedVector2Array([Vector2(camp.x, camp.z)]), 0.6 * map.grid.hex_size])
	map.set_clearings(&"road", cleared)
	map.set_gates(gates)


func _may_have_props(spot: RoadSpot, road: RoadNetwork) -> bool:
	return not map.site_cells.has(spot.hex) and not road.has_deck(spot.hex)


func _spot_transform(spot: RoadSpot) -> Transform3D:
	var at := map.grid.axial_to_world(spot.hex)
	at.y = spot.height(map.grid, Vector2(at.x, at.z)) + 0.3 * map.grid.hex_size
	return Transform3D(Basis(), at)


func _marker_transform(hex: Vector2i) -> Transform3D:
	var spot := map.grid.axial_to_world(hex)
	spot.y = map.grid.road_y(Vector2(spot.x, spot.z), map.grid.get_height(hex)) \
			+ 0.3 * map.grid.hex_size
	return Transform3D(Basis(), spot)


func _marker_mesh(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	var size := map.grid.hex_size
	mesh.top_radius = top * size
	mesh.bottom_radius = bottom * size
	mesh.height = height * size
	return mesh


func _matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _make_mesh_instance(instance_name: String, material: Material,
		parent: Node = self) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = instance_name
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _build_hand_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HandUI"
	add_child(layer)
	var box := Ui.column(layer)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN

	_hint = Ui.label(box)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var row := Ui.row(box)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pieces_label = Ui.label(row)
	_pieces_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pieces_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pieces_label.custom_minimum_size.x = 84.0
	_card_row = Ui.row(row)
	_redraw_button = Ui.button(row, "Redraw", _redraw)
	_discard_button = Ui.button(row, "", discard_held)
	_discard_button.tooltip_text = "Throw the held card away and draw another. Each more before the same wave costs twice as much."
	_skip_button = Ui.button(row, "Skip road\n+%d gold" % balance.skip_gold, skip_road)
	_skip_button.tooltip_text = "Lay no road before this wave: you get gold and a new hand for after it."
	_tear_back_button = Ui.button(row, "", tear_back)


func _refresh_hand_ui() -> void:
	for button in _card_row.get_children():
		button.queue_free()
	for index in hand.count():
		var piece := hand.piece_at(index)
		var button := Button.new()
		var detail := piece.special()
		if detail == "":
			detail = "%d cell%s" % [piece.length(), "" if piece.length() == 1 else "s"]
		button.text = "%s\n%s" % [piece.display_name, detail]
		button.custom_minimum_size = Vector2(96, 64)
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.set_pressed_no_signal(index == held_card)
		button.disabled = not building_enabled or not may_lay_more() or not _fits_anywhere(index)
		button.pressed.connect(hold_card.bind(index))
		_card_row.add_child(button)
		if piece == hand.basic:
			_card_row.move_child(button, _card_row.get_child_count() - hand.count())
	_redraw_button.disabled = not building_enabled or not _is_stuck() or _is_dead() or _is_skipped
	_skip_button.disabled = not can_skip_road()
	_pieces_label.visible = pieces_allowed() > 0 and _network().has_road()
	if not building_enabled:
		_pieces_label.text = "Road\nlocked"
	elif _is_skipped:
		_pieces_label.text = "Road\nskipped"
	else:
		_pieces_label.text = "Road\n%d of %d" % [pieces_laid(), pieces_allowed()]
	_update_tear_back_button()
	_update_discard_button()


func _update_discard_button() -> void:
	_discard_button.text = "Swap card\n%d gold [X]" % discard_price()
	_discard_button.disabled = not can_discard()


func _update_tear_back_button() -> void:
	var cost := tear_back_price()
	if _free_tear_backs_left > 0:
		_tear_back_button.text = "Tear back\nfree"
	elif cost > 0:
		_tear_back_button.text = "Tear back\n%d gold" % cost
	else:
		_tear_back_button.text = "Tear back"
	_tear_back_button.disabled = not can_tear_back()
	var tip := "Take back the most recent piece; a card comes back into your hand"
	if not _network().can_take_back() and _network().addition_count() > RoadNetwork.FIRST_PIECE:
		tip += ".\nThe road up to a captured settlement can't be torn back"
	_tear_back_button.tooltip_text = tip + "."


func save_state() -> Dictionary:
	return {
		"network": _network().save_state(),
		"hand": hand.save_state(),
		"played": SaveFile.paths_of(_played),
		"additions_at_break": _additions_at_break,
		"free_tear_backs_used": free_tear_backs - _free_tear_backs_left,
		"discards": _discards,
		"skipped": _is_skipped,
	}


func load_state(state: Dictionary) -> void:
	drop_card()
	network = null
	_network().load_state(state["network"])
	hand.load_state(state["hand"])
	_played.clear()
	for path: String in state["played"]:
		_played.append(load(path))
	_additions_at_break = state["additions_at_break"]
	_discards = state.get("discards", 0)
	_is_skipped = state.get("skipped", false)
	_free_tear_backs_left = free_tear_backs - int(state["free_tear_backs_used"])
	_refresh()
