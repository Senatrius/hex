class_name TowerBuilder
extends Node3D
## Places towers. Press a tower's button (or its number key), then click a free
## land hex: not water, not road, not the camp and not another tower. The cells
## the tower would shoot into are highlighted (road cells brighter), and a
## directional tower is turned with the mouse wheel or R before clicking.
## Right-click or Esc cancels (a right drag moves the camera instead). Towers
## can be built once the road has started, during waves too, and the road
## cannot grow through them.
## Click a tower to select it and see its cells, then sell it with the Sell
## button or Delete. Between waves selling refunds the full cost, during a wave
## only part of it. The UI is a placeholder.

signal tower_built(tower: Tower)
signal tower_sold(tower: Tower)
## Emitted after a tower goes up a level (see level_up()).
signal tower_levelled(tower: Tower)
## Started (true) or stopped placing a tower.
signal placing_changed(is_placing: bool)

## Input actions that toggle placing each kind of tower: place_tower_1 for the
## first in tower_scenes, and so on. Any missing from the project are added
## with the number keys, so they can be rebound in Project Settings > Input Map.
const PLACE_ACTION_PREFIX := "place_tower_"
## Keys the place actions get by default, in tower order: 1 to 9, then 0.
const DEFAULT_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
## Input action that sells the selected tower. Added with Delete and Backspace
## if the project does not define it.
const SELL_ACTION := &"sell_tower"
## Input action that levels up the selected tower (plain levels only: upgrade
## choices are picked with their buttons). Added with U if the project does
## not define it.
const LEVEL_UP_ACTION := &"level_up_tower"
## Input action that turns a directional tower being placed one step
## clockwise. Added with R if the project does not define it. The mouse wheel
## turns it too (instead of zooming) while placing one.
const ROTATE_ACTION := &"rotate_tower"
## Input action that gives the selected tower the next target order. Added with
## T if the project does not define it.
const TARGET_ACTION := &"next_target_order"


## What the builder needs to know about one kind of tower, read once from its
## scene. The template (never in the tree) answers placement questions; it gets
## the grid and road before each.
class Kind:
	var scene: PackedScene
	var display_name: String
	var cost: int
	var pattern: TargetPattern
	var template: Tower
	## What new towers of this kind go for first.
	var target_order: TargetOrder.Rule

	func _init(p_scene: PackedScene) -> void:
		scene = p_scene
		template = scene.instantiate() as Tower
		display_name = template.display_name
		cost = template.cost
		pattern = template.pattern
		target_order = template.target_order

	func is_directional() -> bool:
		return pattern != null and pattern.is_directional()


## Clear ground around a tower, as a part of hex_size.
const TOWER_CLEARING := 0.5
## The most upgrades a milestone can offer.
const MOST_CHOICES := 4

@export var map: MapGenerator
@export var selector: HexSelector
@export var road_builder: RoadBuilder
@export var treasury: Treasury
## Tells whether a wave is running, for the refund. Optional: without it every
## sale refunds in full.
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

## The towers the player has here, out of tower_scenes: the others can't be
## built. Empty: all of them. Set by IslandScene.
var available: Array[PackedScene] = []
## Every tower, by the cell it stands on.
var towers: Dictionary[Vector2i, Tower] = {}
## Set by RegionEffects (this script doesn't know it): the stat changes a
## region makes to a tower on a hex (tower, hex) -> Array[StatChange], and
## what the region does there for the player (hex) -> String.
var region_changes_at: Callable
var region_note_at: Callable
## Other stat changes that go by where a tower stands, by source (see
## add_changes_source()).
var _changes_sources: Dictionary[StringName, Callable] = {}
## What the things behind those changes do for a tower on a hex, for the
## player, by source: (tower, hex) -> String (see add_note_source()).
var _note_sources: Dictionary[StringName, Callable] = {}
var kinds: Array[Kind] = []
## The index in `kinds` being placed, or -1 when not placing.
var placing := -1:
	set(value):
		var was_placing := is_placing()
		placing = value
		if is_node_ready():
			_refresh()
		if is_placing() != was_placing:
			placing_changed.emit(is_placing())
## Which of HexGrid.DIRECTIONS a directional tower being placed faces. Kept
## between placements, so a row of towers can face the same way.
var facing := 0

var _towers: Node3D
var _highlight: MeshInstance3D
var _highlight_material: MarkMaterial
var _right_click := RightClick.new()
var _buttons: Array[Button] = []
var _hint: Label
var _sell_button: Button
## What the selected tower goes for first.
var _order_row: HBoxContainer
var _order_choice: OptionButton
var _order_all_button: Button
## The selected tower's level and stats, and its level-up buttons.
var _level_label: Label
var _level_button: Button
var _refresh_queued := false
var _choice_buttons: Array[Button] = []


func _ready() -> void:
	for index in tower_scenes.size():
		kinds.append(Kind.new(tower_scenes[index]))
		var action := _place_action(index)
		if not InputMap.has_action(action) and index < DEFAULT_KEYS.size():
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = DEFAULT_KEYS[index]
			InputMap.action_add_event(action, key)
	if not InputMap.has_action(SELL_ACTION):
		InputMap.add_action(SELL_ACTION)
		for keycode: Key in [KEY_DELETE, KEY_BACKSPACE]:
			var key := InputEventKey.new()
			key.physical_keycode = keycode
			InputMap.action_add_event(SELL_ACTION, key)
	if not InputMap.has_action(LEVEL_UP_ACTION):
		InputMap.add_action(LEVEL_UP_ACTION)
		var level_key := InputEventKey.new()
		level_key.physical_keycode = KEY_U
		InputMap.action_add_event(LEVEL_UP_ACTION, level_key)
	if not InputMap.has_action(ROTATE_ACTION):
		InputMap.add_action(ROTATE_ACTION)
		var rotate_key := InputEventKey.new()
		rotate_key.physical_keycode = KEY_R
		InputMap.action_add_event(ROTATE_ACTION, rotate_key)
	if not InputMap.has_action(TARGET_ACTION):
		InputMap.add_action(TARGET_ACTION)
		var target_key := InputEventKey.new()
		target_key.physical_keycode = KEY_T
		InputMap.action_add_event(TARGET_ACTION, target_key)

	_towers = Node3D.new()
	# Shots live here too: drawn smoothly between the steps they move in.
	_towers.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
	_towers.name = "Towers"
	add_child(_towers)
	_highlight = MeshInstance3D.new()
	_highlight.name = "TargetCells"
	_highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_highlight.visible = false
	_highlight.layers |= ZoomScale.MAP_LAYER
	_highlight_material = MarkMaterial.new()
	# The mesh's vertex colours carry how opaque each part is.
	_highlight_material.use_vertex_colors()
	_highlight.material_override = _highlight_material
	add_child(_highlight)
	selector.hex_selected.connect(_on_hex_selected)
	selector.hex_hovered.connect(_on_hex_hovered)
	selector.selection_cleared.connect(_refresh)
	if wave_spawner != null:
		wave_spawner.wave_started.connect(func(_wave: int) -> void: _refresh())
		wave_spawner.wave_finished.connect(func(_wave: int) -> void: _refresh())
	road_builder.road_changed.connect(_refresh)
	# Holding a road card and placing a tower exclude each other.
	road_builder.card_held_changed.connect(func(holding: bool) -> void:
		if holding:
			placing = -1)
	treasury.gold_changed.connect(func(_gold: int) -> void: _queue_refresh())
	_build_ui()
	_refresh()


func _exit_tree() -> void:
	# The kinds' templates never enter the tree, so nothing else frees them.
	for kind in kinds:
		if is_instance_valid(kind.template):
			kind.template.free()


func _unhandled_input(event: InputEvent) -> void:
	# Fed every event, so it knows where the button went down.
	var right_clicked := _right_click.ended_by(event)
	for index in kinds.size():
		if InputMap.has_action(_place_action(index)) \
				and event.is_action_pressed(_place_action(index)):
			_toggle_placing(index)
			get_viewport().set_input_as_handled()
			return
	if is_placing() and kinds[placing].is_directional():
		var turn := _turn_from(event)
		if turn != 0:
			facing = posmod(facing + turn, 6)
			_refresh()
			get_viewport().set_input_as_handled()
			return
	if is_placing() and (event.is_action_pressed("ui_cancel") or right_clicked):
		placing = -1
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(SELL_ACTION) and selected_tower() != null:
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


## Steps `event` turns a directional tower: 1 clockwise, -1 the other way,
## 0 if it is not a turn. This node comes after the camera in the scene, so it
## sees the wheel first and the camera does not zoom while a tower is turned.
func _turn_from(event: InputEvent) -> int:
	if event.is_action_pressed(ROTATE_ACTION):
		return 1
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		match wheel.button_index:
			MOUSE_BUTTON_WHEEL_DOWN:
				return 1
			MOUSE_BUTTON_WHEEL_UP:
				return -1
	return 0


## Whether the player has the tower `scene` makes on this island.
func is_available(scene: PackedScene) -> bool:
	return tower_scenes.has(scene) and (available.is_empty() or available.has(scene))


func can_start_placing(kind: int) -> bool:
	var road := road_builder.network
	return is_available(kinds[kind].scene) and road != null and road.has_road() and treasury.can_afford(kinds[kind].cost)


## Whether a tower of `kind` (the one being placed if -1; a plain land tower
## if none) may go on `hex` facing `p_facing` (`facing` if -1), ignoring its
## cost.
func can_place(hex: Vector2i, kind: int = -1, p_facing: int = -1) -> bool:
	var road := road_builder.network
	if road == null or not road.has_road() or road.exit_onto(hex) != null:
		# Cells open ends point at stay free, so a tower can't cut the road off.
		return false
	if kind < 0:
		kind = placing
	var template := _template(kind)
	var ground := template.ground if template != null else Tower.Ground.LAND
	if ground == Tower.Ground.WATER:
		if not _is_free_water(hex):
			return false
	# can_build_on() rules out water, road, the camp and blocked cells, and
	# every tower blocks its cell.
	elif not road.can_build_on(hex):
		return false
	if template == null:
		return true
	var turned := (facing if p_facing < 0 else p_facing) if kinds[kind].is_directional() else 0
	return template.can_stand_at(hex, turned)


## Whether a tower of `scene` could be built on `hex`, whichever way it faces:
## the ground is right and nothing is in the way.
func is_open_for(hex: Vector2i, scene: PackedScene) -> bool:
	for index in kinds.size():
		if kinds[index].scene.resource_path == scene.resource_path:
			for turned in (6 if kinds[index].is_directional() else 1):
				if can_place(hex, index, turned):
					return true
	return false


## Whether `hex` is water with no road (a bridge), site or tower on it.
func _is_free_water(hex: Vector2i) -> bool:
	var grid := map.grid
	var road := road_builder.network
	return grid.has_hex(hex) and grid.get_height(hex) == 0 and not road.has_cell(hex) \
			and not road.blocked.has(hex) and not road.site_cells.has(hex) and not towers.has(hex)


## Kind `kind`'s template, set up with the current grid and road; null if
## `kind` is out of range.
func _template(kind: int) -> Tower:
	if kind < 0 or kind >= kinds.size():
		return null
	var template := kinds[kind].template
	template.grid = map.grid
	template.map_transform = map.global_transform
	template.road = road_builder.network
	template.cell_length = HexGrid.SQRT3 * map.grid.hex_size
	return template


## Builds a tower of `kind` on `hex`. A directional one faces
## HexGrid.DIRECTIONS[p_facing].
func place(hex: Vector2i, kind: int, p_facing: int = facing) -> Tower:
	if not can_place(hex, kind, p_facing) or not treasury.spend(kinds[kind].cost):
		return null
	var tower := _raise(hex, kind, p_facing)
	_clear_scenery()
	# The hand's playable cards may have changed now that the cell is blocked.
	road_builder.refresh()
	tower_built.emit(tower)
	return tower


## Puts a tower of `kind` on `hex`, whether or not it may go there.
func _raise(hex: Vector2i, kind: int, p_facing: int) -> Tower:
	var grid := map.grid
	var tower := kinds[kind].scene.instantiate() as Tower
	tower.name = "Tower_%d_%d" % [hex.x, hex.y]
	var turned := p_facing if kinds[kind].is_directional() else 0
	tower.cell_length = HexGrid.SQRT3 * grid.hex_size
	tower.grid = grid
	tower.map_transform = map.global_transform
	tower.road = road_builder.network
	tower.place(hex, turned)
	tower.target_order = kinds[kind].target_order
	_towers.add_child(tower)
	var spot := grid.axial_to_world(hex)
	var flat := Vector2(spot.x, spot.z)
	# On water it floats on the surface (road_y gives the bridge deck height).
	spot.y = grid.road_y(flat, 0) if tower.ground == Tower.Ground.WATER \
			else grid.surface_y(flat, grid.get_height(hex))
	# A directional tower's front (-Z) points the way it faces.
	var turn_basis := Basis()
	if kinds[kind].is_directional():
		var ahead := grid.axial_to_world(hex + HexGrid.DIRECTIONS[turned]) - grid.axial_to_world(hex)
		turn_basis = Basis.looking_at(Vector3(ahead.x, 0.0, ahead.z))
	# Grid positions are in map space.
	tower.global_transform = map.global_transform * Transform3D(turn_basis, spot)
	towers[hex] = tower
	road_builder.network.blocked[hex] = true
	for source in _changes_sources:
		tower.set_outside_changes(source, _changes_sources[source].call(tower, hex))
	return tower


## Gold given back for selling `tower` right now: what it cost to build and
## level up, in full between waves.
func refund_for(tower: Tower) -> int:
	var spent := tower.cost + tower.invested
	var wave_running := wave_spawner != null and wave_spawner.running
	return floori(spent * wave_refund_ratio) if wave_running else spent


## Whether the tower on `hex` can go up a level now: it
## has levels left and the gold is there.
func can_level_up(hex: Vector2i) -> bool:
	var tower: Tower = towers.get(hex)
	return tower != null and not tower.dormant and tower.can_level_up() \
			and treasury.can_afford(tower.level_up_cost())


## Levels up the tower on `hex` and pays for it. At a
## milestone level, `perk` must be one of its next_choices(); otherwise leave
## it out. Returns whether it went up.
func level_up(hex: Vector2i, perk: TowerPerk = null) -> bool:
	if not can_level_up(hex):
		return false
	var tower: Tower = towers.get(hex)
	var price := tower.level_up_cost()
	if not tower.level_up(perk):
		return false
	treasury.spend(price)
	tower_levelled.emit(tower)
	_refresh()
	return true


## Has the tower on `hex` go for enemies in `rule`'s order.
func set_target_order(hex: Vector2i, rule: TargetOrder.Rule) -> void:
	var tower: Tower = towers.get(hex)
	if tower != null:
		tower.target_order = rule
		_refresh()


## Has every tower like the one on `hex`, and those built later, use its
## target order.
func share_target_order(hex: Vector2i) -> void:
	var tower: Tower = towers.get(hex)
	if tower == null:
		return
	for other in _all_towers():
		if other.scene_file_path == tower.scene_file_path:
			other.target_order = tower.target_order
	for kind in kinds:
		if kind.scene.resource_path == tower.scene_file_path:
			kind.target_order = tower.target_order
	_refresh()


## Adds stat changes that go by where a tower stands: `changes_at` is
## (tower, hex) -> Array[StatChange]. They reach every tower, standing or built later, and the
## placing preview. Call refresh_changes() when what it gives changes.
func add_changes_source(source: StringName, changes_at: Callable) -> void:
	_changes_sources[source] = changes_at
	refresh_changes(source)


## Adds lines about `tower` standing on `hex` to the placing hint and the
## selected tower's text: `note_at` is (tower, hex) -> String, empty for none.
func add_note_source(source: StringName, note_at: Callable) -> void:
	_note_sources[source] = note_at


## What being below the enemies' level costs `tower`, if anything.
func _level_note(tower: Tower) -> String:
	if wave_spawner == null or tower.damage <= 0.0:
		return ""
	var wave := wave_spawner.wave if wave_spawner.running else wave_spawner.wave + 1
	var enemy_level := wave_spawner.enemy_level(wave)
	var loss := roundi((1.0 - Damage.level_factor(tower.level, enemy_level)) * 100.0)
	return "\nEnemies are level %d: it does %d%% less damage to them" % [enemy_level, loss] if loss > 0 else ""


func _notes_for(tower: Tower, hex: Vector2i) -> String:
	var text := ""
	for source in _note_sources:
		var note: String = _note_sources[source].call(tower, hex)
		if note != "":
			text += "\n" + note
	return text


func remove_changes_source(source: StringName) -> void:
	_changes_sources.erase(source)
	var none: Array[StatChange] = []
	for tower in _all_towers():
		tower.set_outside_changes(source, none)
	for kind in kinds:
		kind.template.set_outside_changes(source, none)
	_refresh()


## Asks `source` again what it gives every tower.
func refresh_changes(source: StringName) -> void:
	for tower in _all_towers():
		tower.set_outside_changes(source, _changes_sources[source].call(tower, tower.cell))
	_refresh()


## Every tower on the map.
func _all_towers() -> Array[Tower]:
	var all: Array[Tower] = []
	for node in get_tree().get_nodes_in_group(Tower.GROUP):
		var tower := node as Tower
		if tower != null and not tower.is_queued_for_deletion():
			all.append(tower)
	return all


## Draws the highlighted cells again (their outlines' thickness goes by the
## zoom).
func refresh_highlight() -> void:
	_update_highlight(_shown_cells())


## Keeps trees and rocks away from the towers.
func _clear_scenery() -> void:
	var cleared := {}
	for hex: Vector2i in towers:
		var spot := map.grid.axial_to_world(hex)
		cleared[hex] = [[PackedVector2Array([Vector2(spot.x, spot.z)]), TOWER_CLEARING * map.grid.hex_size]]
	map.set_clearings(&"towers", cleared)


## Removes the tower on `hex` and refunds it. Returns the refund, or -1 if
## there was no tower.
func sell(hex: Vector2i) -> int:
	var tower: Tower = towers.get(hex)
	if tower == null:
		return -1
	var refund := refund_for(tower)
	towers.erase(hex)
	road_builder.network.blocked.erase(hex)
	_clear_scenery()
	# Freed at the end of the frame; dormant so it cannot fire before that.
	tower.dormant = true
	tower.queue_free()
	treasury.earn(refund)
	# The freed cell may let the road through again.
	road_builder.refresh()
	tower_sold.emit(tower)
	_refresh()
	return refund


## The tower on the selected hex, or null.
func selected_tower() -> Tower:
	return towers.get(selector.selected_hex)


## Starts placing `kind`, or stops if it was already being placed.
func _toggle_placing(kind: int) -> void:
	placing = kind if placing != kind and can_start_placing(kind) else -1
	if is_placing():
		road_builder.drop_card()


func _on_hex_selected(hex: Vector2i) -> void:
	if is_placing() and place(hex, placing) != null:
		placing = -1
	else:
		_refresh()


func _on_hex_hovered(_hex: Vector2i) -> void:
	_refresh()


## The cells the tower being placed would shoot into from the hovered hex, or
## those of the selected tower. Empty when there is neither.
func _shown_cells() -> Array[Vector2i]:
	if is_placing():
		if selector.hovered_hex == HexGrid.NO_HEX:
			return []
		var turned := facing if kinds[placing].is_directional() else 0
		var template := _template(placing)
		if region_changes_at.is_valid():
			# The region changes its reach before it's even built.
			template.set_region(region_changes_at.call(template, selector.hovered_hex), "")
		for source in _changes_sources:
			template.set_outside_changes(source, _changes_sources[source].call(template, selector.hovered_hex))
		return template.covered_cells_at(selector.hovered_hex, turned)
	if selected_tower() != null:
		# A tower in a formation shows the cells of the formation's tower.
		return selected_tower().target_cells()
	return []


## Shows `cells` (green or red while placing, by whether the hovered hex takes
## a tower; yellow for a selected tower), with road cells brighter.
func _update_highlight(cells: Array[Vector2i]) -> void:
	_highlight.visible = not cells.is_empty()
	if cells.is_empty():
		return
	if is_placing():
		_highlight_material.color = valid_color if can_place(selector.hovered_hex) \
				else invalid_color
	else:
		_highlight_material.color = selected_color
	_highlight.mesh = _build_cells_mesh(cells)
	# The mesh is built in map space.
	_highlight.global_transform = map.global_transform


## How many of `cells` have road on them.
func _road_cells_in(cells: Array[Vector2i]) -> int:
	var count := 0
	for hex in cells:
		if road_builder.network.has_cell(hex):
			count += 1
	return count


## Refreshes at the end of the frame, unless something did before then: paying
## for a thing changes the gold and then refreshes anyway.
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
		if kinds[placing].is_directional():
			_hint.text += ", scroll or R to turn"
		_hint.text += ". Right-click or Esc cancels."
		if region_note_at.is_valid() and selector.hovered_hex != HexGrid.NO_HEX:
			var note: String = region_note_at.call(selector.hovered_hex)
			if note != "":
				_hint.text += "\n" + note
		if selector.hovered_hex != HexGrid.NO_HEX:
			_hint.text += _notes_for(_template(placing), selector.hovered_hex)
	var tower := selected_tower()
	_sell_button.visible = tower != null and not is_placing()
	if tower != null:
		_sell_button.text = "Sell %s (+%d gold)" % [tower.display_name, refund_for(tower)]
		if tower.formation != null:
			_sell_button.text += ", breaks %s" % tower.formation.recipe.display_name
	_update_level_ui()
	_update_highlight(cells)


## The selected tower's level line, and its level-up button or the two upgrade
## choices at a milestone.
func _update_level_ui() -> void:
	var tower := selected_tower()
	var shown := tower != null and not is_placing()
	_level_label.visible = shown
	_order_row.visible = shown and tower.chooses_targets()
	var choices: Array[TowerPerk] = []
	var can_level := shown and not tower.dormant and tower.can_level_up()
	if can_level:
		choices = tower.next_choices()
	# Never hidden and shown again: a button under the mouse would blink and
	# drop its press on every level.
	_level_button.visible = can_level and choices.is_empty()
	for index in _choice_buttons.size():
		_choice_buttons[index].visible = index < choices.size()
	if not shown:
		return
	var text := "%s, level %d" % [tower.display_name, tower.level]
	if tower.levels != null:
		text += "/%d" % tower.levels.max_level
	text += ": " + tower.stat_summary()
	if not tower.perks.is_empty():
		text += ". Upgrades: " + ", ".join(tower.perks.map(func(perk: TowerPerk) -> String: return perk.display_name))
	if tower.region_note != "":
		text += "\n" + tower.region_note
	text += _level_note(tower)
	text += _notes_for(tower, tower.cell)
	_level_label.text = text
	_order_choice.select(tower.target_order)
	_order_all_button.text = "Same for every %s" % tower.display_name.to_lower()
	if not can_level:
		return
	var price := tower.level_up_cost()
	var affordable := treasury.can_afford(price)
	if choices.is_empty():
		_level_button.disabled = not affordable
		_level_button.text = "Level %d (%d gold) [%s]" % [tower.level + 1, price, _action_key_name(LEVEL_UP_ACTION)]
		return
	for index in mini(choices.size(), _choice_buttons.size()):
		var perk := choices[index]
		var button := _choice_buttons[index]
		button.disabled = not affordable
		button.text = "Level %d: %s (%d gold)" % [tower.level + 1, perk.display_name, price]
		button.tooltip_text = perk.description


## The key bound to `action` (its first key event), or "" if none.
static func _action_key_name(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key != null:
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return ""


## Flat cell shapes for `cells` on the map, in map space: a see-through fill
## (brighter on road) and a solid outline along each cell's border, at the top
## of its terrain or on the water. Vertex colours carry the opacity; the
## material carries the colour.
func _build_cells_mesh(cells: Array[Vector2i]) -> ArrayMesh:
	var grid := map.grid
	var width := outline_width * grid.hex_size * ZoomScale.line_scale()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for hex in cells:
		if not grid.has_hex(hex):
			continue
		var level := grid.get_height(hex)
		# On water, the shapes lie flat on its surface; on land they follow
		# the ground.
		var on_water := level <= 0 and map.water
		var height_at := func(point: Vector2) -> float:
			if on_water:
				return maxf(grid.surface_y(point, 0), map.water_surface_y()) + highlight_lift
			return grid.surface_y(point, maxi(level, 0)) + highlight_lift
		var centre_3d := grid.axial_to_world(hex)
		var centre := Vector2(centre_3d.x, centre_3d.z)
		var border := HexSelector.ground_outline(grid, hex)
		var fill := Color(1, 1, 1, road_fill_opacity if road_builder.network.has_cell(hex)
				else fill_opacity)
		var line := Color(1, 1, 1, 1)
		var first := vertices.size()
		# Centre, then per border point: the outer point and the inner one.
		vertices.append(Vector3(centre.x, height_at.call(centre), centre.y))
		colors.append(fill)
		for point in border:
			var inner := point + (centre - point).limit_length(width)
			vertices.append(Vector3(point.x, height_at.call(point), point.y))
			colors.append(line)
			vertices.append(Vector3(inner.x, height_at.call(inner), inner.y))
			colors.append(line)
		# The fill reaches the inner points through copies coloured as fill.
		var fill_start := vertices.size()
		for point in border:
			var inner := point + (centre - point).limit_length(width)
			vertices.append(Vector3(inner.x, height_at.call(inner), inner.y))
			colors.append(fill)
		var count := border.size()
		for i in count:
			var next := (i + 1) % count
			var outer := first + 1 + i * 2
			var next_outer := first + 1 + next * 2
			indices.append_array([outer, next_outer, outer + 1, outer + 1, next_outer, next_outer + 1])
			indices.append_array([first, fill_start + i, fill_start + next])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	if not vertices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The key bound to placing tower `index` (the first key event of its
## action, so rebinding shows), or "" if none.
static func _key_name(index: int) -> String:
	var action := _place_action(index)
	if not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null:
			continue
		var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return OS.get_keycode_string(code)
	return ""


static func _place_action(index: int) -> StringName:
	return StringName(PLACE_ACTION_PREFIX + str(index + 1))


## Placeholder UI: a toggle button per tower under the wave UI, a hint while
## placing, and a sell button below while a tower is selected.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TowerUI"
	add_child(layer)
	# The tower buttons wrap onto more rows when they don't fit; the hint and
	# the sell button go under them. The containers let clicks through to the
	# map.
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	column.offset_left = 16
	column.offset_right = -16
	column.offset_top = 56
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(column)
	var box := HFlowContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(box)
	for index in kinds.size():
		var kind := kinds[index]
		var button := Button.new()
		var key_name := _key_name(index)
		button.text = "%s%s (%d gold)" % ["" if key_name.is_empty() else key_name + ": ",
				kind.display_name, kind.cost]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.toggled.connect(func(_on: bool) -> void: _toggle_placing(index))
		box.add_child(button)
		_buttons.append(button)
	_hint = Label.new()
	column.add_child(_hint)
	_level_label = Label.new()
	_level_label.visible = false
	column.add_child(_level_label)
	var level_row := HBoxContainer.new()
	level_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(level_row)
	_level_button = Button.new()
	_level_button.focus_mode = Control.FOCUS_NONE
	_level_button.visible = false
	_level_button.pressed.connect(func() -> void:
		if selected_tower() != null:
			level_up(selected_tower().cell))
	level_row.add_child(_level_button)
	for index in MOST_CHOICES:
		var choice := Button.new()
		choice.focus_mode = Control.FOCUS_NONE
		choice.visible = false
		choice.pressed.connect(func() -> void:
			if selected_tower() == null:
				return
			var hex := selected_tower().cell
			var choices := (towers[hex] as Tower).next_choices()
			if index < choices.size():
				level_up(hex, choices[index]))
		level_row.add_child(choice)
		_choice_buttons.append(choice)
	_order_row = HBoxContainer.new()
	_order_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_order_row.visible = false
	column.add_child(_order_row)
	var order_label := Label.new()
	order_label.text = "Target first [%s]:" % _action_key_name(TARGET_ACTION)
	_order_row.add_child(order_label)
	_order_choice = OptionButton.new()
	_order_choice.focus_mode = Control.FOCUS_NONE
	for rule: TargetOrder.Rule in TargetOrder.Rule.values():
		_order_choice.add_item(TargetOrder.name_of(rule), rule)
	_order_choice.item_selected.connect(func(index: int) -> void:
		if selected_tower() != null:
			set_target_order(selected_tower().cell, index as TargetOrder.Rule))
	_order_row.add_child(_order_choice)
	_order_all_button = Button.new()
	_order_all_button.focus_mode = Control.FOCUS_NONE
	_order_all_button.pressed.connect(func() -> void:
		if selected_tower() != null:
			share_target_order(selected_tower().cell))
	_order_row.add_child(_order_all_button)
	_sell_button = Button.new()
	_sell_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_sell_button.focus_mode = Control.FOCUS_NONE
	_sell_button.visible = false
	_sell_button.pressed.connect(func() -> void:
		if selected_tower() != null:
			sell(selected_tower().cell))
	column.add_child(_sell_button)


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
			# Not a tower of this island any more.
			continue
		var tower := _raise(saved["hex"], kind, saved["facing"])
		tower.load_state(saved)
		raised.append(tower)
	_clear_scenery()
	road_builder.refresh()
	for tower in raised:
		tower_built.emit(tower)
