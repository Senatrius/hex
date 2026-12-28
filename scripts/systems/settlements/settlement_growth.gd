class_name SettlementGrowth
extends Node3D
## Captured settlements grow: click one to see what its kind can build (see
## RewardPool), pay for a building and place it on a free hex touching the
## settlement, which becomes part of it. What the building does reaches the
## whole island. Each building can stand once per island, and each settlement
## has room for one per entry in `costs`; those after the first open up once it
## has gone `calm_waves` waves without a raid.
##
## A raided settlement's buildings do nothing until it recovers (when it pays
## gold again; see WaveSpawner.raid_waves). The UI is a placeholder until there
## is a proper HUD.

signal building_built(site: MapSite, building: Building, hex: Vector2i)
## Started (true) or stopped choosing a spot for a building.
signal placing_changed(is_placing: bool)

## Empty ground round a building's middle, as a part of hex_size.
const BUILDING_CLEARING := 0.4
## Width of the panel's texts and buttons, in pixels.
const PANEL_WIDTH := 300.0
## Most of the screen's height the list of buildings takes; it scrolls past that.
const LIST_SHARE := 0.5

@export var reward_system: RewardSystem
@export var treasury: Treasury
## For what settlements give the capital. Optional.
@export var capital_defence: CapitalDefence
## Gold for a settlement's first building, its second, and so on. Its length is
## how many each can have.
@export var costs: Array[int] = [30, 60]
## Waves without a raid it takes to open up each building after the first.
@export_range(0, 20) var calm_waves: int = 3

@export_group("Placing")
@export var spot_color := Color(0.45, 0.85, 1.0, 0.9)
@export var valid_color := Color(0.4, 1.0, 0.5, 0.9)
## Width of the outlines, as a part of hex_size.
@export_range(0.01, 0.5, 0.01) var outline_width: float = 0.08
@export var outline_lift: float = 0.05
@export_group("")


## A building standing on the map.
class Placed:
	var building: Building
	var hex: Vector2i
	var node: Node3D


## What a captured settlement has built so far.
class Town:
	var placed: Array[Placed] = []
	## Waves it has gone without a raid towards its next building.
	var calm := 0
	## Raided, or only just captured: the current wave doesn't count.
	var disturbed := true


## Captured settlements by site index.
var towns: Dictionary[int, Town] = {}

var _placing: Building
var _placing_site: MapSite
var _right_click := RightClick.new()
var _buildings: Node3D
var _outlines: MeshInstance3D
var _ghost: Node3D
var _panel: PanelContainer
var _title: Label
var _status: Label
var _scroll: ScrollContainer
var _choices: VBoxContainer


func _ready() -> void:
	_buildings = Node3D.new()
	_buildings.name = "Buildings"
	add_child(_buildings)
	_outlines = MeshInstance3D.new()
	_outlines.name = "Spots"
	_outlines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outlines.layers |= ZoomScale.MAP_LAYER
	_outlines.visible = false
	_outlines.material_override = HexBand.material()
	add_child(_outlines)
	_build_ui()

	var spawner := reward_system.wave_spawner
	spawner.siege_won.connect(_on_siege_won)
	spawner.settlement_raided.connect(_on_raided)
	spawner.wave_finished.connect(_on_wave_finished)
	var builder := reward_system.road_builder()
	builder.road_changed.connect(_refresh)
	builder.selector.hex_selected.connect(_on_hex_selected)
	builder.selector.selection_cleared.connect(_refresh)
	builder.selector.hex_hovered.connect(func(_hex: Vector2i) -> void: _update_spots())
	# Holding a road card, placing a tower and placing a building exclude each
	# other.
	builder.card_held_changed.connect(func(holding: bool) -> void:
		if holding:
			stop_placing())
	reward_system.tower_builder.placing_changed.connect(func(placing: bool) -> void:
		if placing:
			stop_placing())
	treasury.gold_changed.connect(func(_gold: int) -> void: _refresh())
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	# Fed every event, so it knows where the button went down.
	var right_clicked := _right_click.ended_by(event)
	if is_placing() and (right_clicked or event.is_action_pressed("ui_cancel")):
		stop_placing()
		get_viewport().set_input_as_handled()


## The settlement selected on the map (captured or not, not the capital), or
## null.
func selected_site() -> MapSite:
	var map := _map()
	var hex := reward_system.road_builder().selector.selected_hex
	if not map.site_cells.has(hex):
		return null
	var site := map.sites[map.site_cells[hex]]
	return site if reward_system.pool_of(site) != null else null


## Every building standing on the map.
func all_placed() -> Array[Placed]:
	var all: Array[Placed] = []
	for index in towns:
		all.append_array(towns[index].placed)
	return all


## Whether `building` already stands somewhere on the island.
func is_built(building: Building) -> bool:
	return all_placed().any(func(placed: Placed) -> bool: return placed.building == building)


## What `site`'s next building costs, or -1 if it has no room left.
func next_cost(site: MapSite) -> int:
	var town: Town = towns.get(site.index)
	var built := town.placed.size() if town != null else 0
	return costs[built] if built < costs.size() else -1


## Waves without a raid left until `site`'s next building opens up.
func waves_until_open(site: MapSite) -> int:
	var town: Town = towns.get(site.index)
	if town == null or town.placed.is_empty():
		return 0
	return maxi(calm_waves * town.placed.size() - town.calm, 0)


## Why `site` can't build anything right now, for the player; "" if it can.
func closed_reason(site: MapSite) -> String:
	if not towns.has(site.index):
		return "Capture it to build one of these:"
	if next_cost(site) < 0:
		return "No room for more buildings."
	if site.raided_waves > 0:
		return "Raided: its buildings do nothing for %s." % _waves(site.raided_waves)
	var waves := waves_until_open(site)
	if waves > 0:
		return "Room for another building after %s without a raid." % _waves(waves)
	return ""


## Whether `site` can build `building` now, somewhere.
func can_build(site: MapSite, building: Building) -> bool:
	return reward_system.buildings_of(site).has(building) and closed_reason(site) == "" \
			and not is_built(building) and building.reward.is_available(reward_system) \
			and treasury.can_afford(next_cost(site))


## Whether a building of `site` may go on `hex`: free land touching the
## settlement, with no cliff between them, that no open end of the road points
## at and that doesn't touch another settlement.
func can_build_at(site: MapSite, hex: Vector2i) -> bool:
	var map := _map()
	var road := reward_system.road_builder().network
	if not road.can_build_on(hex):
		return false
	for exit in road.open_exits():
		if exit.target == hex:
			return false
	var touches := false
	for direction in HexGrid.DIRECTIONS:
		var index: int = map.site_cells.get(hex + direction, -1)
		if index == site.index:
			touches = touches or not map.grid.is_cliff(hex, hex + direction)
		elif index >= 0 and map.sites[index].is_settlement():
			return false
	return touches


## Every hex a building of `site` may go on.
func spots_for(site: MapSite) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	for cell in site.cells:
		for direction in HexGrid.DIRECTIONS:
			var hex := cell + direction
			if not spots.has(hex) and can_build_at(site, hex):
				spots.append(hex)
	return spots


## Pays for `building` and puts it on `hex` as part of `site`. Returns whether
## it did.
func build(site: MapSite, building: Building, hex: Vector2i) -> bool:
	if not can_build(site, building) or not can_build_at(site, hex):
		return false
	treasury.spend(next_cost(site))
	_put_up(site, building, hex)
	reward_system.start(building.reward)
	building_built.emit(site, building, hex)
	reward_system.road_builder().refresh()
	return true


## Has `site` grow onto `hex` with `building` on it.
func _put_up(site: MapSite, building: Building, hex: Vector2i) -> void:
	var map := _map()
	var builder := reward_system.road_builder()
	map.grow_site(site, hex)
	builder.network.grow_captured(site.index, hex)

	var placed := Placed.new()
	placed.building = building
	placed.hex = hex
	placed.node = _make_model(building, hex, site)
	towns[site.index].placed.append(placed)
	var cleared := {}
	for other in all_placed():
		var centre := map.grid.axial_to_world(other.hex)
		cleared[other.hex] = [[PackedVector2Array([Vector2(centre.x, centre.z)]),
				BUILDING_CLEARING * map.grid.hex_size]]
	map.set_clearings(&"buildings", cleared)


func is_placing() -> bool:
	return _placing != null


## Starts choosing a spot for `building` next to `site`.
func start_placing(site: MapSite, building: Building) -> void:
	if not can_build(site, building):
		return
	reward_system.road_builder().drop_card()
	reward_system.tower_builder.placing = -1
	_placing = building
	_placing_site = site
	placing_changed.emit(true)
	_refresh()


func stop_placing() -> void:
	if not is_placing():
		return
	_placing = null
	_placing_site = null
	placing_changed.emit(false)
	_refresh()


## Draws the outlines again (their thickness goes by the zoom).
func refresh_outlines() -> void:
	_update_spots()


func _map() -> MapGenerator:
	return reward_system.road_builder().map


static func _waves(count: int) -> String:
	return "%d wave%s" % [count, "" if count == 1 else "s"]


func _on_hex_selected(hex: Vector2i) -> void:
	if is_placing() and can_build_at(_placing_site, hex):
		var site := _placing_site
		var building := _placing
		stop_placing()
		build(site, building, hex)
	_refresh()


func _on_siege_won(site: MapSite) -> void:
	if reward_system.pool_of(site) != null:
		towns[site.index] = Town.new()
	_refresh()


func _on_raided(site: MapSite) -> void:
	var town: Town = towns.get(site.index)
	if town == null:
		return
	town.calm = 0
	town.disturbed = true
	for placed in town.placed:
		reward_system.stop(placed.building.reward)
	if _placing_site == site:
		stop_placing()
	_refresh()


func _on_wave_finished(_wave: int) -> void:
	for index in towns:
		var town := towns[index]
		if not town.disturbed:
			town.calm += 1
		town.disturbed = false
		if _map().sites[index].raided_waves <= 0:
			for placed in town.placed:
				reward_system.start(placed.building.reward)
	_refresh()


## The building's model on `hex`, its front towards the settlement's middle.
func _make_model(building: Building, hex: Vector2i, site: MapSite) -> Node3D:
	if building.model == null:
		return null
	var map := _map()
	var node := building.model.instantiate() as Node3D
	_buildings.add_child(node)
	var at := map.grid.axial_to_world(hex)
	var towards := site.centre(map.grid) - at
	towards.y = 0.0
	at.y = map.grid.surface_y(Vector2(at.x, at.z), map.grid.get_height(hex))
	var facing := Basis()
	if towards.length_squared() > 0.001:
		facing = Basis.looking_at(towards)
	node.global_transform = map.global_transform * Transform3D(facing, at)
	return node


func _refresh() -> void:
	if is_placing() and not can_build(_placing_site, _placing):
		stop_placing()
		return
	_update_spots()
	_update_panel()


## While placing: the hexes the building may go on, the hovered one brighter
## with the building on it.
func _update_spots() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_outlines.visible = is_placing()
	if not is_placing():
		return
	var map := _map()
	var hovered := reward_system.road_builder().selector.hovered_hex
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spots := spots_for(_placing_site)
	for hex in spots:
		st.set_color(valid_color if hex == hovered else spot_color)
		HexBand.add(st, map.grid, hex, outline_width, outline_lift)
	_outlines.mesh = st.commit()
	_outlines.global_transform = map.global_transform
	if spots.has(hovered):
		_ghost = _make_model(_placing, hovered, _placing_site)


## Placeholder panel on the right: the selected settlement and what it can
## build.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SettlementUI"
	add_child(layer)
	# A container over the whole screen keeps the panel at its smallest size,
	# in the middle of the right side.
	var screen := MarginContainer.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_theme_constant_override("margin_right", 16)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	screen.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	_title = Label.new()
	box.add_child(_title)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = PANEL_WIDTH
	box.add_child(_status)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_choices = VBoxContainer.new()
	_scroll.add_child(_choices)


func _update_panel() -> void:
	for child in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_scroll.custom_minimum_size.y = 0.0
	if not is_placing() and _is_capital_selected():
		_panel.visible = true
		_title.text = "Capital"
		var hex := reward_system.road_builder().selector.selected_hex
		_status.text = capital_defence.report(_map().sites[_map().site_cells[hex]])
		return
	var site := _placing_site if is_placing() else selected_site()
	_panel.visible = site != null
	if site == null:
		return
	var pool := reward_system.pool_of(site)
	_title.text = pool.display_name
	var town: Town = towns.get(site.index)
	if town != null:
		_title.text += "   (buildings %d/%d)" % [town.placed.size(), costs.size()]
	_status.text = closed_reason(site)
	if is_placing():
		_status.text = "Click an outlined hex to place the %s. Right-click or Esc cancels." \
				% _placing.display_name.to_lower()
	elif _status.text == "":
		_status.text = "Choose a building (%d gold). It works for the whole island." % next_cost(site)
		if spots_for(site).is_empty():
			_status.text = "There is no free hex next to it to build on."
	if capital_defence != null and capital_defence.supply_of(site) != null:
		var gives := capital_defence.describe(capital_defence.supply_of(site),
				capital_defence.capital_of(site))
		if capital_defence.is_supplying(site):
			_status.text = "Gives the %s %s until you capture it.\n%s" % [
					"capital" if capital_defence.capitals().size() == 1 else "nearest capital",
					gives, _status.text]
	for building in reward_system.buildings_of(site):
		# Nothing for towers the player doesn't have here.
		if not building.reward.is_available(reward_system) and not is_built(building):
			continue
		var button := Button.new()
		button.text = building.display_name
		if is_built(building):
			button.text += " (built)"
		button.text += "\n" + building.description()
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.x = PANEL_WIDTH
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.set_pressed_no_signal(building == _placing)
		button.disabled = not can_build(site, building) or spots_for(site).is_empty()
		button.pressed.connect(_on_choice_pressed.bind(site, building))
		_choices.add_child(button)
	_fit_list.call_deferred()


func _is_capital_selected() -> bool:
	var map := _map()
	var hex := reward_system.road_builder().selector.selected_hex
	return capital_defence != null and map.site_cells.has(hex) \
			and map.sites[map.site_cells[hex]].is_capital()


func _on_choice_pressed(site: MapSite, building: Building) -> void:
	if building == _placing:
		stop_placing()
	else:
		start_placing(site, building)


## Makes the list as high as its buttons, up to LIST_SHARE of the screen.
func _fit_list() -> void:
	_scroll.custom_minimum_size.y = minf(_choices.get_combined_minimum_size().y,
			get_viewport().get_visible_rect().size.y * LIST_SHARE)


func save_state() -> Dictionary:
	var saved := {}
	for index in towns:
		var town := towns[index]
		saved[index] = {
			"calm": town.calm,
			"disturbed": town.disturbed,
			"placed": town.placed.map(func(placed: Placed) -> Array:
				return [placed.building.resource_path, placed.hex]),
		}
	return {"towns": saved}


func load_state(state: Dictionary) -> void:
	for index: int in state["towns"]:
		var saved: Dictionary = state["towns"][index]
		var site := _map().sites[index]
		var town := Town.new()
		town.calm = saved["calm"]
		town.disturbed = saved["disturbed"]
		towns[index] = town
		for placed: Array in saved["placed"]:
			var building: Building = load(placed[0])
			_put_up(site, building, placed[1])
			if site.raided_waves <= 0:
				reward_system.start(building.reward)
	if capital_defence != null:
		capital_defence.refresh()
	_refresh()
