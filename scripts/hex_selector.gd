class_name HexSelector
extends Node3D

signal hex_selected(hex: Vector2i)
signal selection_cleared
signal hex_hovered(hex: Vector2i)

@export var map: MapGenerator
@export var selection_color: Color = Color(1.0, 0.92, 0.55)
@export var hover_color: Color = Color(1.0, 1.0, 1.0, 0.45)
## Width of the outline band, as a fraction of hex_size.
@export_range(0.01, 0.5) var outline_width: float = 0.08
## How far outlines float above the terrain top, to avoid flickering.
@export var outline_lift: float = 0.01

var selected_hex: Vector2i = HexGrid.NO_HEX
var hovered_hex: Vector2i = HexGrid.NO_HEX

var _selection_outline: MeshInstance3D
var _hover_outline: MeshInstance3D
var _hover_stale := false


func _ready() -> void:
	_hover_outline = _make_outline("HoverOutline", hover_color)
	_selection_outline = _make_outline("SelectionOutline", selection_color)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_stale = true
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select_at(click.position)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _hover_stale:
		_hover_stale = false
		_set_hovered(pick(get_viewport().get_mouse_position()))


func pick(screen_position: Vector2) -> Vector2i:
	var camera := get_viewport().get_camera_3d()
	if camera == null or map == null or map.grid == null:
		return HexGrid.NO_HEX
	var to_map := map.global_transform.affine_inverse()
	var ray_origin := to_map * camera.project_ray_origin(screen_position)
	var ray_direction := (to_map.basis * camera.project_ray_normal(screen_position)).normalized()
	return map.grid.pick(ray_origin, ray_direction)


func select_at(screen_position: Vector2) -> void:
	var hex := pick(screen_position)
	if hex == HexGrid.NO_HEX:
		clear_selection()
	else:
		select(hex)


func select(hex: Vector2i) -> void:
	selected_hex = hex
	_show_outline(_selection_outline, hex)
	_update_hover_visibility()
	hex_selected.emit(hex)


func clear_selection() -> void:
	if selected_hex == HexGrid.NO_HEX:
		return
	selected_hex = HexGrid.NO_HEX
	_selection_outline.visible = false
	_update_hover_visibility()
	selection_cleared.emit()


func refresh_outlines() -> void:
	if selected_hex != HexGrid.NO_HEX:
		_show_outline(_selection_outline, selected_hex)
	if hovered_hex != HexGrid.NO_HEX:
		_show_outline(_hover_outline, hovered_hex)
	_update_hover_visibility()


func _set_hovered(hex: Vector2i) -> void:
	if hex == hovered_hex:
		return
	hovered_hex = hex
	if hex != HexGrid.NO_HEX:
		_show_outline(_hover_outline, hex)
	_update_hover_visibility()
	hex_hovered.emit(hex)


func _update_hover_visibility() -> void:
	_hover_outline.visible = hovered_hex != HexGrid.NO_HEX and hovered_hex != selected_hex


func _make_outline(outline_name: String, color: Color) -> MeshInstance3D:
	var outline := MeshInstance3D.new()
	outline.name = outline_name
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.visible = false
	outline.material_override = MarkMaterial.new(color)
	outline.layers |= ZoomScale.MAP_LAYER
	add_child(outline)
	return outline


func _show_outline(outline: MeshInstance3D, hex: Vector2i) -> void:
	outline.mesh = HexBand.mesh(map.grid, [hex], outline_width, outline_lift)
	outline.global_transform = map.global_transform
	outline.visible = true
