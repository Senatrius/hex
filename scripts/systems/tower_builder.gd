class_name TowerBuilder
extends Node3D

signal tower_built(tower: Tower)
signal tower_sold(tower: Tower)
signal tower_levelled(tower: Tower)
signal refreshed
signal placing_changed(is_placing: bool)

const LEVEL_UP_ACTION := &"level_up_tower"
const TARGET_ACTION := &"next_target_order"


class Kind:
	var scene: PackedScene
	var display_name: String
	var cost: int
	var pattern: TargetPattern
	var template: Tower
	var target_order: TargetOrder.Rule

	func _init(p_scene: PackedScene, balance: GameBalance) -> void:
		scene = p_scene
		template = balance.make(scene) as Tower
		display_name = template.display_name
		cost = template.cost
		pattern = template.pattern
		target_order = template.target_order

const TOWER_CLEARING := 0.5
const WATER_LIFT := 0.08
const WHOLE_HEX := 1.0
const PANEL_ROOM := 332.0

@export var map: MapGenerator
@export var selector: HexSelector
@export var road_builder: RoadBuilder
@export var treasury: Treasury
@export var wave_spawner: WaveSpawner
## The towers that can be built, one button each, in this order.
@export var tower_scenes: Array[PackedScene] = [
	preload("res://scenes/tower.tscn"),
	preload("res://scenes/cannon_tower.tscn"),
	preload("res://scenes/ballista_tower.tscn"),
	preload("res://scenes/flame_tower.tscn"),
	preload("res://scenes/chain_tower.tscn"),
	preload("res://scenes/sprayer_tower.tscn"),
	preload("res://scenes/net_tower.tscn"),
	preload("res://scenes/roller_tower.tscn"),
	preload("res://scenes/pontoon_tower.tscn"),
	preload("res://scenes/sniper_tower.tscn"),
]
## Part of a tower's cost given back when it is sold during a wave.
@export_range(0.0, 1.0) var wave_refund_ratio: float = 0.5

@export_group("Target cells")
## Target cells while placing where a tower may go.
@export var valid_color: Color = Color(0.4, 1.0, 0.5, 0.9)
## Target cells while placing where a tower may not go.
@export var invalid_color: Color = Color(1.0, 0.35, 0.3, 0.9)
## Target cells of the selected tower.
@export var selected_color: Color = Color(1.0, 0.92, 0.55, 0.9)
## Opacity of a target cell's fill, times the colour's.
@export_range(0.0, 1.0) var fill_opacity: float = 0.2
## Opacity of the fill of target cells with road on them, which are what
## matter.
@export_range(0.0, 1.0) var road_fill_opacity: float = 0.55
## Width of a target cell's outline, as a fraction of hex_size.
@export_range(0.0, 0.5) var outline_width: float = 0.06
## How far the target cells float above the terrain top (or water).
@export var highlight_lift: float = 0.03

var available: Array[PackedScene] = []
var towers: Dictionary[Vector2i, Tower] = {}
var occupied: Dictionary[Vector2i, Tower] = {}
var _changes_sources: Dictionary[StringName, Callable] = {}
var _note_sources: Dictionary[StringName, Callable] = {}
var kinds: Array[Kind] = []
var balance: GameBalance = GameBalance.usual()
var placing := -1:
	set(value):
		var was_placing := is_placing()
		placing = value
		if is_node_ready():
			_refresh()
		if is_placing() != was_placing:
			placing_changed.emit(is_placing())
var facing := 0

var _towers: Node3D
var _highlight: MeshInstance3D
var _highlight_material: MarkMaterial
var _right_click := HeldInput.new()
var _buttons: Array[Button] = []
var _hint: Label
var _refresh_queued := false


func _ready() -> void:
	for index in tower_scenes.size():
		kinds.append(Kind.new(tower_scenes[index], balance))
	_towers = Node3D.new()
	_towers.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
	_towers.name = "Towers"
	add_child(_towers)
	_highlight = MeshInstance3D.new()
	_highlight.name = "TargetCells"
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight.visible = false
	_highlight.layers |= ZoomScale.MAP_LAYER
	_highlight_material = MarkMaterial.new()
	_highlight_material.use_vertex_colors()
	_highlight.material_override = _highlight_material
	add_child(_highlight)
	selector.hex_selected.connect(_on_hex_selected)
	selector.hex_hovered.connect(_on_hex_hovered)
	selector.selection_cleared.connect(_refresh)
	wave_spawner.wave_starting.connect(func() -> void:
		for tower: Tower in towers.values():
			tower.tally.begin_wave())
	wave_spawner.wave_started.connect(func(_wave: int) -> void: _refresh())
	wave_spawner.wave_finished.connect(func(_wave: int) -> void: _refresh())
	road_builder.road_changed.connect(_refresh)
	road_builder.card_held_changed.connect(func(holding: bool) -> void:
		if holding:
			placing = -1)
	treasury.gold_changed.connect(func(_gold: int) -> void: _queue_refresh())
	_build_ui()
	_refresh()


func _exit_tree() -> void:
	for kind in kinds:
		if is_instance_valid(kind.template):
			kind.template.free()


func _unhandled_input(event: InputEvent) -> void:
	var right_clicked := _right_click.ended_by(event)
	for index in kinds.size():
		if event.is_action_pressed("place_tower_%d" % (index + 1)):
			_toggle_placing(index)
			get_viewport().set_input_as_handled()
			return
	if is_placing() and kinds[placing].template.is_turnable():
		var turn := HeldInput.turn_from(event)
		if turn != 0:
			_turn(turn)
			_refresh()
			get_viewport().set_input_as_handled()
			return
	if is_placing() and (event.is_action_pressed("ui_cancel") or right_clicked):
		placing = -1
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"sell_tower") and selected_tower() != null:
		sell(selected_tower().cell)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(TARGET_ACTION) and selected_tower() != null:
		var tower := selected_tower()
		if tower.chooses_targets():
			set_target_order(selected_tower().cell,
					posmod(tower.target_order + 1, TargetOrder.Rule.size()) as TargetOrder.Rule)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(LEVEL_UP_ACTION) and selected_tower() != null \
			and selected_tower().next_choices().is_empty():
		level_up(selected_tower().cell)
		get_viewport().set_input_as_handled()


func is_placing() -> bool:
	return placing >= 0


func is_available(scene: PackedScene) -> bool:
	return tower_scenes.has(scene) and (available.is_empty() or available.has(scene))


func can_start_placing(kind: int) -> bool:
	var road := road_builder.network
	return is_available(kinds[kind].scene) and road != null and road.has_road() and treasury.can_afford(kinds[kind].cost)


func can_place(hex: Vector2i, kind: int = -1, p_facing: int = -1) -> bool:
	var road := road_builder.network
	var template := _template(placing if kind < 0 else kind)
	if road == null or not road.has_road() or template == null:
		return false
	var turned := facing if p_facing < 0 else p_facing
	var stands := template.hexes_at(hex, turned)
	if not stands.all(_is_free.bind(template.ground)):
		return false
	var levels := stands.map(map.grid.get_height)
	var steps := 1 if template.ground == Tower.Ground.WATER else map.grid.cliff_levels
	return levels.max() - levels.min() < steps and template.can_stand_at(hex, turned)


func _is_free(hex: Vector2i, ground: Tower.Ground) -> bool:
	var road := road_builder.network
	return road.exit_onto(hex) == null \
			and (_is_free_water(hex) if ground == Tower.Ground.WATER else road.can_build_on(hex))


func _turned_at(hex: Vector2i) -> int:
	var template := kinds[placing].template
	if template.pattern.is_directional() or can_place(hex, placing, facing):
		return facing
	for step in range(1, 6):
		if can_place(hex, placing, posmod(facing + step, 6)):
			return posmod(facing + step, 6)
	return facing


func _turn(step: int) -> void:
	var template := kinds[placing].template
	var hex := selector.hovered_hex
	var from := _turned_at(hex)
	var shape := _shape_of(template, from)
	facing = posmod(from + step, 6)
	if template.pattern.is_directional():
		return
	var has_choice := range(6).any(func(turned: int) -> bool:
		return _shape_of(template, turned) != shape and can_place(hex, placing, turned))
	for i in 6:
		if _shape_of(template, facing) != shape and (not has_choice or can_place(hex, placing, facing)):
			return
		facing = posmod(facing + step, 6)


func _shape_of(template: Tower, turned: int) -> Array[Vector2i]:
	var shape := template.hexes_at(Vector2i.ZERO, turned)
	shape.sort()
	return shape


func is_open_for(hex: Vector2i, scene: PackedScene) -> bool:
	for index in kinds.size():
		if kinds[index].scene.resource_path == scene.resource_path:
			var template := kinds[index].template
			for turned in (6 if template.is_turnable() else 1):
				for own in template.hexes_at(Vector2i.ZERO, turned):
					if can_place(hex - own, index, turned):
						return true
	return false


func _is_free_water(hex: Vector2i) -> bool:
	var grid := map.grid
	var road := road_builder.network
	return grid.has_hex(hex) and grid.is_water(hex) and not road.has_cell(hex) \
			and not road.blocked.has(hex) and not road.site_cells.has(hex)


func _template(kind: int) -> Tower:
	if kind < 0 or kind >= kinds.size():
		return null
	var template := kinds[kind].template
	template.grid = map.grid
	template.map_transform = map.global_transform
	template.road = road_builder.network
	template.cell_length = HexGrid.SQRT3 * map.grid.hex_size
	return template


func place(hex: Vector2i, kind: int, p_facing: int = facing) -> Tower:
	if not can_place(hex, kind, p_facing) or not treasury.spend(kinds[kind].cost):
		return null
	var tower := _raise(hex, kind, p_facing)
	_clear_scenery()
	road_builder.refresh()
	tower_built.emit(tower)
	return tower


func _raise(hex: Vector2i, kind: int, p_facing: int) -> Tower:
	var grid := map.grid
	var tower := balance.make(kinds[kind].scene) as Tower
	tower.name = "Tower_%d_%d" % [hex.x, hex.y]
	var turned := p_facing if tower.is_turnable() else 0
	tower.cell_length = HexGrid.SQRT3 * grid.hex_size
	tower.grid = grid
	tower.map_transform = map.global_transform
	tower.road = road_builder.network
	tower.place(hex, turned)
	tower.target_order = kinds[kind].target_order
	_towers.add_child(tower)
	var spot := grid.axial_to_world(hex)
	var flat := Vector2(spot.x, spot.z)
	spot.y = grid.top_y(hex) + WATER_LIFT * grid.hex_size if tower.ground == Tower.Ground.WATER \
			else grid.surface_y(flat, tower.hexes().map(grid.get_height).max())
	var turn_basis := Basis()
	if tower.is_turnable():
		var ahead := grid.axial_to_world(hex + HexGrid.DIRECTIONS[turned]) - grid.axial_to_world(hex)
		turn_basis = Basis.looking_at(Vector3(ahead.x, 0.0, ahead.z))
	tower.global_transform = map.global_transform * Transform3D(turn_basis, spot)
	towers[hex] = tower
	for own in tower.hexes():
		occupied[own] = tower
		road_builder.network.blocked[own] = true
	for source in _changes_sources:
		tower.set_outside_changes(source, _changes_sources[source].call(tower, hex))
	return tower


func refund_for(tower: Tower) -> int:
	var spent := tower.cost + tower.invested
	return floori(spent * wave_refund_ratio) if wave_spawner.running else spent


func can_level_up(hex: Vector2i) -> bool:
	var tower: Tower = occupied.get(hex)
	return tower != null and tower.can_level_up() \
			and treasury.can_afford(tower.level_up_cost())


func level_up(hex: Vector2i, perk: TowerPerk = null) -> bool:
	if not can_level_up(hex):
		return false
	var tower: Tower = occupied.get(hex)
	var price := tower.level_up_cost()
	if not tower.level_up(perk):
		return false
	treasury.spend(price)
	tower_levelled.emit(tower)
	_refresh()
	return true


func set_target_order(hex: Vector2i, rule: TargetOrder.Rule) -> void:
	var tower: Tower = occupied.get(hex)
	if tower != null:
		tower.target_order = rule
		_refresh()


func share_target_order(hex: Vector2i) -> void:
	var tower: Tower = occupied.get(hex)
	if tower == null:
		return
	for other: Tower in towers.values():
		if other.scene_file_path == tower.scene_file_path:
			other.target_order = tower.target_order
	for kind in kinds:
		if kind.scene.resource_path == tower.scene_file_path:
			kind.target_order = tower.target_order
	_refresh()


func add_changes_source(source: StringName, changes_at: Callable) -> void:
	_changes_sources[source] = changes_at
	refresh_changes(source)


func add_note_source(source: StringName, note_at: Callable) -> void:
	_note_sources[source] = note_at


func is_wave_running() -> bool:
	return wave_spawner.running


func notes_on(tower: Tower) -> String:
	return "\n".join([tower.stat_note(), _level_note(tower).strip_edges(),
			_notes_for(tower, tower.cell).strip_edges()].filter(func(note: String) -> bool: return note != ""))


func _level_note(tower: Tower) -> String:
	if tower.damage <= 0.0:
		return ""
	var wave := wave_spawner.wave if wave_spawner.running else wave_spawner.wave + 1
	var enemy_level := wave_spawner.enemy_level(wave)
	var loss := roundi((1.0 - Damage.level_factor(tower.level, enemy_level)) * 100.0)
	return "\nEnemies are level %d: it does %d%% less damage to them" % [enemy_level, loss] if loss > 0 else ""


func _notes_for(tower: Tower, hex: Vector2i) -> String:
	var text := "" if tower.hits_fliers else "\nGround only: it can't hit fliers."
	for source in _note_sources:
		var note: String = _note_sources[source].call(tower, hex)
		if note != "":
			text += "\n" + note
	return text


func remove_changes_source(source: StringName) -> void:
	_changes_sources.erase(source)
	var none: Array[StatChange] = []
	for tower: Tower in towers.values():
		tower.set_outside_changes(source, none)
	for kind in kinds:
		kind.template.set_outside_changes(source, none)
	_refresh()


func refresh_changes(source: StringName) -> void:
	for tower: Tower in towers.values():
		tower.set_outside_changes(source, _changes_sources[source].call(tower, tower.cell))
	_refresh()


func refresh_highlight() -> void:
	_update_highlight(_shown_cells())


func _clear_scenery() -> void:
	var cleared := {}
	for hex in occupied:
		var spot := map.grid.axial_to_world(hex)
		var radius := TOWER_CLEARING if occupied[hex].footprint.is_empty() else WHOLE_HEX
		cleared[hex] = [[PackedVector2Array([Vector2(spot.x, spot.z)]), radius * map.grid.hex_size]]
	map.set_clearings(&"towers", cleared)


func sell(hex: Vector2i) -> int:
	var tower: Tower = occupied.get(hex)
	if tower == null:
		return -1
	var refund := refund_for(tower)
	towers.erase(tower.cell)
	for own in tower.hexes():
		occupied.erase(own)
		road_builder.network.blocked.erase(own)
	_clear_scenery()
	tower.dormant = true
	tower.queue_free()
	treasury.earn(refund)
	road_builder.refresh()
	tower_sold.emit(tower)
	_refresh()
	return refund


func selected_tower() -> Tower:
	return occupied.get(selector.selected_hex)


func _toggle_placing(kind: int) -> void:
	placing = kind if placing != kind and can_start_placing(kind) else -1
	if is_placing():
		road_builder.drop_card()


func _on_hex_selected(hex: Vector2i) -> void:
	if is_placing() and place(hex, placing, _turned_at(hex)) != null:
		placing = -1
	else:
		_refresh()


func _on_hex_hovered(_hex: Vector2i) -> void:
	_refresh()


func held_tower() -> Tower:
	var template := _template(placing)
	if template != null:
		template.cell = selector.hovered_hex
		template.facing = _turned_at(template.cell)
	return template


func _shown_cells() -> Array[Vector2i]:
	if is_placing():
		if selector.hovered_hex == HexGrid.NO_HEX:
			return []
		var template := held_tower()
		for source in _changes_sources:
			template.set_outside_changes(source, _changes_sources[source].call(template, selector.hovered_hex))
		return template.target_cells()
	if selected_tower() != null:
		return selected_tower().target_cells()
	return []


func _update_highlight(cells: Array[Vector2i]) -> void:
	_highlight.visible = not cells.is_empty()
	if cells.is_empty():
		return
	if is_placing():
		_highlight_material.color = valid_color \
				if can_place(selector.hovered_hex, placing, _turned_at(selector.hovered_hex)) else invalid_color
	else:
		_highlight_material.color = selected_color
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tower := kinds[placing].template if is_placing() else selected_tower()
	var stands := tower.hexes().filter(map.grid.has_hex)
	st.set_color(Color(Color.WHITE, 0.75))
	for hex in stands:
		HexBand.add_fill(st, map.grid, hex, 0.0, highlight_lift)
	st.set_color(Color.WHITE)
	HexBand.add_outline(st, map.grid, stands, outline_width * 2.0, highlight_lift)
	for hex in cells:
		if map.grid.has_hex(hex) and not stands.has(hex):
			st.set_color(Color.WHITE)
			HexBand.add(st, map.grid, hex, outline_width, highlight_lift)
			st.set_color(Color(Color.WHITE, road_fill_opacity if road_builder.network.has_cell(hex)
					else fill_opacity))
			HexBand.add_fill(st, map.grid, hex, outline_width, highlight_lift)
	_highlight.mesh = st.commit()
	_highlight.global_transform = map.global_transform


func _road_cells_in(cells: Array[Vector2i]) -> int:
	var count := 0
	for hex in cells:
		if road_builder.network.has_cell(hex):
			count += 1
	return count


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	(func() -> void:
		if _refresh_queued:
			_refresh()
	).call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if is_placing() and not can_start_placing(placing):
		placing = -1
		return
	for index in kinds.size():
		var button := _buttons[index]
		button.visible = is_available(kinds[index].scene)
		button.disabled = placing != index and not can_start_placing(index)
		button.set_pressed_no_signal(placing == index)
	var cells := _shown_cells()
	_hint.text = ""
	if is_placing():
		_hint.text = "Covers %d road cells. Click %s" % [_road_cells_in(cells),
				_template(placing).placement_hint()]
		if kinds[placing].template.is_turnable():
			_hint.text += ", scroll or R to turn"
		_hint.text += ". Right-click or Esc cancels."
		if selector.hovered_hex != HexGrid.NO_HEX:
			_hint.text += _notes_for(_template(placing), selector.hovered_hex)
	_update_highlight(cells)
	refreshed.emit()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TowerUI"
	add_child(layer)
	var column := Ui.column(layer)
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	column.offset_left = 16
	column.offset_right = -PANEL_ROOM
	column.offset_top = 56
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := HFlowContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(box)
	for index in kinds.size():
		var kind := kinds[index]
		var button := Button.new()
		button.text = "%s: %s (%d gold)" % [HeldInput.key_of("place_tower_%d" % (index + 1)),
				kind.display_name, kind.cost]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.toggled.connect(func(_on: bool) -> void: _toggle_placing(index))
		box.add_child(button)
		_buttons.append(button)
	_hint = Ui.label(column)


func save_state() -> Dictionary:
	var saved: Array[Dictionary] = []
	for tower: Tower in towers.values():
		saved.append(tower.save_state())
	return {
		"towers": saved,
		"orders": kinds.map(func(kind: Kind) -> int: return kind.target_order),
		"facing": facing,
	}


func load_state(state: Dictionary) -> void:
	for index in mini(kinds.size(), state["orders"].size()):
		kinds[index].target_order = state["orders"][index]
	facing = state["facing"]
	var raised: Array[Tower] = []
	for saved: Dictionary in state["towers"]:
		var kind := kinds.find_custom(func(other: Kind) -> bool:
			return other.scene.resource_path == saved["scene"])
		if kind < 0:
			continue
		var tower := _raise(saved["hex"], kind, saved["facing"])
		tower.load_state(saved)
		raised.append(tower)
	_clear_scenery()
	road_builder.refresh()
	for tower in raised:
		tower_built.emit(tower)
