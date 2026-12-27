class_name RecipeSketch
extends Control
## A FormationRecipe's layout as a small drawing: its towers as discs with the
## first letter of their name, road and water as filled hexes. One way of
## turning it; it may be built in any, and mirrored.

const TOWER := Color(0.95, 0.85, 0.55)
const ROAD := Color(0.72, 0.58, 0.40)
const WATER := Color(0.35, 0.62, 0.85)
const GROUND := Color(0.45, 0.62, 0.36)

## From the middle of a hex to its corner, in pixels.
@export var hex_size: float = 17.0

var recipe: FormationRecipe:
	set(value):
		recipe = value
		_measure()
		queue_redraw()

## Moves the drawing's middle to that of the control.
var _middle := Vector2.ZERO


func _measure() -> void:
	if recipe == null:
		custom_minimum_size = Vector2.ZERO
		return
	var box := Rect2(Vector2.ZERO, Vector2.ZERO)
	for slot in recipe.slots:
		box = box.expand(_at(slot.offset))
	_middle = box.get_center()
	custom_minimum_size = box.size + Vector2.ONE * hex_size * 2.2


func _draw() -> void:
	if recipe == null:
		return
	for slot in recipe.slots:
		match slot.need:
			FormationSlot.Need.ROAD:
				_draw_hex(slot.offset, ROAD, "")
			FormationSlot.Need.WATER:
				_draw_hex(slot.offset, WATER, "")
			_:
				_draw_hex(slot.offset, GROUND, _letter(slot.tower_scene))
	_draw_hex(Vector2i.ZERO, GROUND, _letter(recipe.core_scene))


func _draw_hex(hex: Vector2i, color: Color, letter: String) -> void:
	var at := _at(hex) - _middle + size * 0.5
	var corners := PackedVector2Array()
	for k in 6:
		corners.append(at + Vector2.from_angle(k * PI / 3.0) * hex_size * 0.94)
	draw_colored_polygon(corners, color)
	if letter.is_empty():
		return
	draw_circle(at, hex_size * 0.62, TOWER)
	var font := get_theme_default_font()
	var font_size := roundi(hex_size * 0.9)
	var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at + Vector2(-width * 0.5, font_size * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, Color(0.15, 0.12, 0.08))


func _at(hex: Vector2i) -> Vector2:
	return Vector2(1.5 * hex.y, HexGrid.SQRT3 * (hex.x + hex.y * 0.5)) * hex_size


static func _letter(tower: PackedScene) -> String:
	return "?" if tower == null else Campaign.tower_name(tower).left(1)
