class_name TowerBuilder
extends Node3D
## Places towers. Press the Tower button (or T), then click a free land hex:
## not water, not road, not the camp and not another tower. Right-click or Esc
## cancels (a right drag moves the camera instead). Towers can be built once
## the road has started, during waves too, and the road cannot grow through
## them. The UI is a placeholder.

signal tower_built(tower: Tower)

## How far, in pixels, the mouse may move between pressing and releasing the
## right button for it to count as a click, not a camera drag.
const CLICK_SLOP := 6.0
## Input action that toggles placing. Added with a T binding if the project
## does not define it, so it can be rebound in Project Settings > Input Map.
const PLACE_ACTION := &"place_tower"

@export var map: MapGenerator
@export var selector: HexSelector
@export var road_builder: RoadBuilder
@export var treasury: Treasury
@export var tower_scene: PackedScene = preload("res://scenes/tower.tscn")
@export var tower_cost: int = 10
@export var valid_color: Color = Color(0.4, 1.0, 0.5, 0.5)
@export var invalid_color: Color = Color(1.0, 0.35, 0.3, 0.5)
## Width of the range ring, as a fraction of hex_size.
@export_range(0.01, 0.5) var ring_width: float = 0.06
## How far the range ring floats above the terrain top.
@export var ring_lift: float = 0.03

## Every tower, by the cell it stands on.
var towers: Dictionary[Vector2i, Tower] = {}
var placing := false:
	set(value):
		placing = value
		if is_node_ready():
			_refresh()

var _towers: Node3D
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D
var _range_cells := 0.0
var _right_press_position := Vector2.INF
var _button: Button
var _hint: Label


func _ready() -> void:
	if not InputMap.has_action(PLACE_ACTION):
		InputMap.add_action(PLACE_ACTION)
		var key := InputEventKey.new()
		key.physical_keycode = KEY_T
		InputMap.action_add_event(PLACE_ACTION, key)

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
	# The ring shows the range the scene's tower has, so read it once.
	var template := tower_scene.instantiate() as Tower
	_range_cells = template.range_cells
	template.free()

	selector.hex_selected.connect(_on_hex_selected)
	selector.hex_hovered.connect(_on_hex_hovered)
	road_builder.road_changed.connect(_refresh)
	treasury.gold_changed.connect(func(_gold: int) -> void: _refresh())
	_build_ui()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(PLACE_ACTION):
		_toggle_placing()
		get_viewport().set_input_as_handled()
	elif placing and (event.is_action_pressed("ui_cancel") or _is_right_click(event)):
		placing = false
		get_viewport().set_input_as_handled()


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


func can_start_placing() -> bool:
	var road := road_builder.network
	return road != null and road.has_road() and treasury.can_afford(tower_cost)


## Whether a tower may go on `hex` right now, ignoring its cost.
func can_place(hex: Vector2i) -> bool:
	var road := road_builder.network
	# can_build_on() rules out water, road, the camp and blocked cells, and
	# every tower blocks its cell.
	return road != null and road.has_road() and road.can_build_on(hex)


func place(hex: Vector2i) -> Tower:
	if not can_place(hex) or not treasury.spend(tower_cost):
		return null
	var grid := map.grid
	var tower := tower_scene.instantiate() as Tower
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


func _toggle_placing() -> void:
	placing = not placing and can_start_placing()


func _on_hex_selected(hex: Vector2i) -> void:
	if not placing:
		return
	if place(hex) != null:
		placing = false


func _on_hex_hovered(hex: Vector2i) -> void:
	_update_ring(hex)


## The range ring around the hovered hex, green where a tower may go.
func _update_ring(hex: Vector2i) -> void:
	_ring.visible = placing and hex != HexGrid.NO_HEX
	if not _ring.visible:
		return
	var grid := map.grid
	if _ring.mesh == null:
		var radius := _range_cells * HexGrid.SQRT3 * grid.hex_size
		_ring.mesh = _build_ring_mesh(radius, ring_width * grid.hex_size)
	_ring_material.albedo_color = valid_color if can_place(hex) else invalid_color
	var spot := grid.axial_to_world(hex)
	spot.y = grid.level_to_y(grid.get_height(hex)) + ring_lift
	_ring.global_transform = map.global_transform * Transform3D(Basis(), spot)


func _refresh() -> void:
	if placing and not can_start_placing():
		placing = false
		return
	_button.text = "Tower (%d gold)" % tower_cost
	_button.disabled = not placing and not can_start_placing()
	_button.set_pressed_no_signal(placing)
	_hint.text = "Click a free land hex. Right-click or Esc cancels." if placing else ""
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


## Placeholder UI: a toggle button under the wave UI, and a hint while placing.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TowerUI"
	add_child(layer)
	var box := HBoxContainer.new()
	box.position = Vector2(16, 56)
	layer.add_child(box)
	_button = Button.new()
	_button.toggle_mode = true
	_button.focus_mode = Control.FOCUS_NONE
	_button.toggled.connect(func(_on: bool) -> void: _toggle_placing())
	box.add_child(_button)
	_hint = Label.new()
	box.add_child(_hint)
