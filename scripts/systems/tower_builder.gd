class_name TowerBuilder
extends Node3D
## Places towers. Press a tower's button (or its number key), then click a free
## land hex: not water, not road, not the camp and not another tower.
## Right-click or Esc cancels (a right drag moves the camera instead). Towers
## can be built once the road has started, during waves too, and the road
## cannot grow through them.
## Click a tower to select it and see its range, then sell it with the Sell
## button or Delete. Between waves selling refunds the full cost, during a wave
## only part of it. The UI is a placeholder.

signal tower_built(tower: Tower)
signal tower_sold(tower: Tower)

## How far, in pixels, the mouse may move between pressing and releasing the
## right button for it to count as a click, not a camera drag.
const CLICK_SLOP := 6.0
## Input actions that toggle placing each kind of tower: place_tower_1 for the
## first in tower_scenes, and so on. Any missing from the project are added
## with the number keys, so they can be rebound in Project Settings > Input Map.
const PLACE_ACTION_PREFIX := "place_tower_"
## Input action that sells the selected tower. Added with Delete and Backspace
## if the project does not define it.
const SELL_ACTION := &"sell_tower"


## What the builder needs to know about one kind of tower, read once from its
## scene.
class Kind:
	var scene: PackedScene
	var display_name: String
	var cost: int
	var range_cells: float

	func _init(p_scene: PackedScene) -> void:
		scene = p_scene
		var template := scene.instantiate() as Tower
		display_name = template.display_name
		cost = template.cost
		range_cells = template.range_cells
		template.free()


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
]
@export var valid_color: Color = Color(0.4, 1.0, 0.5, 0.5)
@export var invalid_color: Color = Color(1.0, 0.35, 0.3, 0.5)
## The range ring of the selected tower.
@export var selected_color: Color = Color(1.0, 0.92, 0.55, 0.5)
## Part of a tower's cost given back when it is sold during a wave.
@export_range(0.0, 1.0) var wave_refund_ratio: float = 0.5
## Width of the range ring, as a fraction of hex_size.
@export_range(0.01, 0.5) var ring_width: float = 0.06
## How far the range ring floats above the terrain top.
@export var ring_lift: float = 0.03

## Every tower, by the cell it stands on.
var towers: Dictionary[Vector2i, Tower] = {}
var kinds: Array[Kind] = []
## The index in `kinds` being placed, or -1 when not placing.
var placing := -1:
	set(value):
		placing = value
		if is_node_ready():
			_refresh()

var _towers: Node3D
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D
## Ring meshes by range in cells, built when first needed.
var _ring_meshes: Dictionary[float, ArrayMesh] = {}
var _right_press_position := Vector2.INF
var _buttons: Array[Button] = []
var _hint: Label
var _sell_button: Button


func _ready() -> void:
	for index in tower_scenes.size():
		kinds.append(Kind.new(tower_scenes[index]))
		var action := _place_action(index)
		if not InputMap.has_action(action) and index < 9:
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = (KEY_1 + index) as Key
			InputMap.action_add_event(action, key)
	if not InputMap.has_action(SELL_ACTION):
		InputMap.add_action(SELL_ACTION)
		for keycode: Key in [KEY_DELETE, KEY_BACKSPACE]:
			var key := InputEventKey.new()
			key.physical_keycode = keycode
			InputMap.action_add_event(SELL_ACTION, key)

	_towers = Node3D.new()
	_towers.name = "Towers"
	add_child(_towers)
	_ring = MeshInstance3D.new()
	_ring.name = "RangeRing"
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring.material_override = _ring_material
	add_child(_ring)
	selector.hex_selected.connect(_on_hex_selected)
	selector.hex_hovered.connect(_on_hex_hovered)
	selector.selection_cleared.connect(_refresh)
	if wave_spawner != null:
		wave_spawner.wave_started.connect(func(_wave: int) -> void: _refresh())
		wave_spawner.wave_finished.connect(func(_wave: int) -> void: _refresh())
	road_builder.road_changed.connect(_refresh)
	treasury.gold_changed.connect(func(_gold: int) -> void: _refresh())
	_build_ui()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	for index in kinds.size():
		if InputMap.has_action(_place_action(index)) \
				and event.is_action_pressed(_place_action(index)):
			_toggle_placing(index)
			get_viewport().set_input_as_handled()
			return
	if is_placing() and (event.is_action_pressed("ui_cancel") or _is_right_click(event)):
		placing = -1
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(SELL_ACTION) and selected_tower() != null:
		sell(selected_tower().cell)
		get_viewport().set_input_as_handled()


func is_placing() -> bool:
	return placing >= 0


## Whether `event` ends a right click: released close to where it was pressed.
## Dragging with the right button moves the camera instead.
func _is_right_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_RIGHT:
		return false
	if click.pressed:
		_right_press_position = click.position
		return false
	return click.position.distance_to(_right_press_position) <= CLICK_SLOP


func can_start_placing(kind: int) -> bool:
	var road := road_builder.network
	return road != null and road.has_road() and treasury.can_afford(kinds[kind].cost)


## Whether a tower may go on `hex` right now, ignoring its cost.
func can_place(hex: Vector2i) -> bool:
	var road := road_builder.network
	# can_build_on() rules out water, road, the camp and blocked cells, and
	# every tower blocks its cell.
	return road != null and road.has_road() and road.can_build_on(hex)


func place(hex: Vector2i, kind: int) -> Tower:
	if not can_place(hex) or not treasury.spend(kinds[kind].cost):
		return null
	var grid := map.grid
	var tower := kinds[kind].scene.instantiate() as Tower
	tower.name = "Tower_%d_%d" % [hex.x, hex.y]
	tower.cell = hex
	tower.cell_length = HexGrid.SQRT3 * grid.hex_size
	_towers.add_child(tower)
	var spot := grid.axial_to_world(hex)
	spot.y = grid.level_to_y(grid.get_height(hex))
	# Grid positions are in map space.
	tower.global_transform = map.global_transform * Transform3D(Basis(), spot)
	towers[hex] = tower
	road_builder.network.blocked[hex] = true
	# The hand's playable cards may have changed now that the cell is blocked.
	road_builder.refresh()
	tower_built.emit(tower)
	return tower


## Gold given back for selling `tower` right now.
func refund_for(tower: Tower) -> int:
	var wave_running := wave_spawner != null and wave_spawner.running
	return floori(tower.cost * wave_refund_ratio) if wave_running else tower.cost


## Removes the tower on `hex` and refunds it. Returns the refund, or -1 if
## there was no tower.
func sell(hex: Vector2i) -> int:
	var tower: Tower = towers.get(hex)
	if tower == null:
		return -1
	var refund := refund_for(tower)
	towers.erase(hex)
	road_builder.network.blocked.erase(hex)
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


func _on_hex_selected(hex: Vector2i) -> void:
	if is_placing() and place(hex, placing) != null:
		placing = -1
	else:
		_refresh()


func _on_hex_hovered(hex: Vector2i) -> void:
	_update_ring(hex)


## While placing, the range ring around the hovered hex, green where a tower
## may go. Otherwise the range of the selected tower, if any.
func _update_ring(hovered: Vector2i) -> void:
	var hex := HexGrid.NO_HEX
	var range_cells := 0.0
	if is_placing():
		hex = hovered
		range_cells = kinds[placing].range_cells
		_ring_material.albedo_color = valid_color if can_place(hex) else invalid_color
	elif selected_tower() != null:
		# A tower in a formation shows the range of the formation's tower.
		var acting := FormationSystem.acting_tower(selected_tower())
		hex = acting.cell
		range_cells = acting.range_cells
		_ring_material.albedo_color = selected_color
	_ring.visible = hex != HexGrid.NO_HEX
	if not _ring.visible:
		return
	var grid := map.grid
	if not _ring_meshes.has(range_cells):
		var radius := range_cells * HexGrid.SQRT3 * grid.hex_size
		_ring_meshes[range_cells] = _build_ring_mesh(radius, ring_width * grid.hex_size)
	_ring.mesh = _ring_meshes[range_cells]
	var spot := grid.axial_to_world(hex)
	spot.y = grid.level_to_y(grid.get_height(hex)) + ring_lift
	_ring.global_transform = map.global_transform * Transform3D(Basis(), spot)


func _refresh() -> void:
	if is_placing() and not can_start_placing(placing):
		placing = -1
		return
	for index in kinds.size():
		var button := _buttons[index]
		button.disabled = placing != index and not can_start_placing(index)
		button.set_pressed_no_signal(placing == index)
	_hint.text = "Click a free land hex. Right-click or Esc cancels." if is_placing() else ""
	var tower := selected_tower()
	_sell_button.visible = tower != null and not is_placing()
	if tower != null:
		_sell_button.text = "Sell %s (+%d gold)" % [tower.display_name, refund_for(tower)]
		if tower.formation != null:
			_sell_button.text += ", breaks %s" % tower.formation.recipe.display_name
	_update_ring(selector.hovered_hex)


## A flat ring of `radius` around the origin, `width` wide, facing up.
static func _build_ring_mesh(radius: float, width: float, segments: int = 64) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in segments:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / segments)
		vertices.append(direction * radius)
		vertices.append(direction * (radius - width))
		var outer := i * 2
		var next_outer := ((i + 1) % segments) * 2
		indices.append_array([outer, next_outer, outer + 1, outer + 1, next_outer, next_outer + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _place_action(index: int) -> StringName:
	return StringName(PLACE_ACTION_PREFIX + str(index + 1))


## Placeholder UI: a toggle button per tower under the wave UI, a hint while
## placing, and a sell button below while a tower is selected.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TowerUI"
	add_child(layer)
	var box := HBoxContainer.new()
	box.position = Vector2(16, 56)
	layer.add_child(box)
	for index in kinds.size():
		var kind := kinds[index]
		var button := Button.new()
		button.text = "%d: %s (%d gold)" % [index + 1, kind.display_name, kind.cost]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.toggled.connect(func(_on: bool) -> void: _toggle_placing(index))
		box.add_child(button)
		_buttons.append(button)
	_hint = Label.new()
	box.add_child(_hint)
	_sell_button = Button.new()
	_sell_button.position = Vector2(16, 96)
	_sell_button.focus_mode = Control.FOCUS_NONE
	_sell_button.visible = false
	_sell_button.pressed.connect(func() -> void:
		if selected_tower() != null:
			sell(selected_tower().cell))
	layer.add_child(_sell_button)
