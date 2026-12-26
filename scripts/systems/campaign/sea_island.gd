class_name SeaIsland
extends Control
## One island on the sea map: its picture, its name and how it stands. Its
## middle is where the control is placed.

signal pressed

const LOCKED_TINT := Color(0.35, 0.45, 0.55, 0.75)
const HOVER_TINT := Color(1.12, 1.12, 1.12)

var island: Island
## Drawn in pixels per unit of the picture's hexes.
var picture_scale := 2.0
var is_chosen := false:
	set(value):
		is_chosen = value
		queue_redraw()

var _picture: ArrayMesh
var _name: Label
var _state: Label


func _init(p_island: Island, picture: ArrayMesh, p_scale: float) -> void:
	island = p_island
	_picture = picture
	picture_scale = p_scale


func _ready() -> void:
	var box := _picture.get_aabb()
	size = Vector2(box.size.x, box.size.y) * picture_scale
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_update_tint)
	mouse_exited.connect(_update_tint)
	_name = _make_label(20, 0.0)
	_name.text = island.display_name
	_state = _make_label(14, 26.0)
	_update_tint()


func set_state(text: String) -> void:
	_state.text = text


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


func _draw() -> void:
	if is_chosen:
		draw_arc(size * 0.5, size.length() * 0.5 + 4.0, 0.0, TAU, 96, Color(1.0, 1.0, 1.0, 0.8), 2.0, true)
	draw_mesh(_picture, null, Transform2D(0.0, Vector2.ONE * picture_scale, 0.0, size * 0.5),
			Color.WHITE if Campaign.is_open(island) else LOCKED_TINT)


func _update_tint() -> void:
	self_modulate = HOVER_TINT if get_rect().has_point(get_parent_control().get_local_mouse_position()) \
			else Color.WHITE


## A line of text under the picture, `below` pixels down.
func _make_label(font_size: int, below: float) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.2, 0.8))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_END
	label.offset_top = 6.0 + below
	label.offset_bottom = label.offset_top
	add_child(label)
	return label
