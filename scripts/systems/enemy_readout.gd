class_name EnemyReadout
extends CanvasLayer
## Health bars over hurt enemies, and the damage they take as numbers that rise
## and fade, coloured by its type. Only looks, and only the player's choice
## (Settings).
##
## All of it is drawn by one control, over the 3D picture and under the rest of
## the UI, so a big wave costs little.
##
## Scene setup: a node with this script in the main scene.

@export var wave_spawner: WaveSpawner

@export_category("Health bars")
## In pixels: zoomed out, and close up. A boss's is boss_width times as wide.
@export var least_width: float = 18.0
@export var most_width: float = 44.0
@export var boss_width: float = 1.8
@export var bar_height: float = 5.0
@export var healthy_color := Color(0.45, 0.9, 0.35)
@export var dying_color := Color(0.95, 0.25, 0.2)
@export var shield_color := Color(0.4, 0.75, 1.0)
@export var back_color := Color(0.0, 0.0, 0.0, 0.65)

@export_category("Damage numbers")
@export var font_size: int = 16
## Of damage the enemy is weak to.
@export var weak_font_size: int = 22
## Damage of one type to one enemy within this many seconds adds up to one
## number: flames and lightning hurt many times a second.
@export var gather_seconds: float = 0.35
@export var shown_seconds: float = 0.9
## How far they rise, in pixels.
@export var rise: float = 34.0
## No more than this at once; the oldest go first.
@export var most_numbers: int = 150
@export var type_colors: Dictionary[Damage.Type, Color] = {
	Damage.Type.NONE: Color(0.85, 0.85, 0.85),
	Damage.Type.PIERCE: Color(1.0, 1.0, 1.0),
	Damage.Type.CRUSH: Color(1.0, 0.8, 0.35),
	Damage.Type.FIRE: Color(1.0, 0.5, 0.2),
	Damage.Type.SHOCK: Color(0.45, 0.85, 1.0),
}

var _canvas: Control
var _numbers: Array[Number] = []
## The number still adding up, by enemy (instance id) and damage type.
var _open: Dictionary[Vector2i, Number] = {}


func _ready() -> void:
	# Over the 3D picture, under the HUD.
	layer = 0
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)
	wave_spawner.enemy_spawned.connect(func(enemy: Enemy) -> void: enemy.hurt.connect(_on_hurt))


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	for number in _numbers:
		number.age += delta
	for key: Vector2i in _open.keys():
		if _open[key].age > gather_seconds:
			_open.erase(key)
	# Made in this order, so the oldest are in front.
	while not _numbers.is_empty() and (_numbers[0].age > shown_seconds or _numbers.size() > most_numbers):
		_numbers.pop_front()
	_canvas.queue_redraw()


func _on_hurt(enemy: Enemy, amount: float, type: Damage.Type) -> void:
	if not Settings.damage_numbers() or enemy.is_hidden():
		return
	var key := Vector2i(enemy.get_instance_id() & 0x7fffffff, type)
	var number: Number = _open.get(key)
	if number == null:
		number = Number.new()
		number.at = _over(enemy)
		number.aside = randf_range(-10.0, 10.0)
		number.color = type_colors.get(type, Color.WHITE)
		number.is_weak = type != Damage.Type.NONE and type == enemy.weakness
		_numbers.append(number)
		_open[key] = number
	number.amount += amount


func _draw_all() -> void:
	var camera := get_viewport().get_camera_3d()
	# The strategy map has its own counters.
	if camera == null or ZoomScale.map_blend > 0.5:
		return
	if Settings.health_bars():
		for node in get_tree().get_nodes_in_group(Enemy.GROUP):
			_draw_bar(camera, node as Enemy)
	var font := _canvas.get_theme_default_font()
	for number in _numbers:
		_draw_number(camera, font, number)


func _draw_bar(camera: Camera3D, enemy: Enemy) -> void:
	var has_lost_shield := enemy.shield > 0.0 and enemy.shield_left() < enemy.shield
	if not enemy.is_visible_in_tree() or (enemy.health >= enemy.max_health and not has_lost_shield):
		return
	var top := _over(enemy)
	if camera.is_position_behind(top):
		return
	var at := camera.unproject_position(top)
	# About as wide as the enemy is on the screen.
	var beside := camera.unproject_position(top + camera.global_basis.x * enemy.basis.get_scale().x)
	var width := clampf(at.distance_to(beside), least_width, most_width) * (boss_width if enemy.boss else 1.0)
	var bar := Rect2(at - Vector2(width * 0.5, bar_height + 4.0), Vector2(width, bar_height))
	var left := clampf(enemy.health / enemy.max_health, 0.0, 1.0)
	_canvas.draw_rect(bar.grow(1.0), back_color)
	_canvas.draw_rect(Rect2(bar.position, Vector2(width * left, bar_height)), dying_color.lerp(healthy_color, left))
	if enemy.shield > 0.0:
		var shield := Rect2(bar.position - Vector2(0.0, 4.0), Vector2(width, 2.0))
		_canvas.draw_rect(shield.grow(1.0), back_color)
		shield.size.x *= clampf(enemy.shield_left() / enemy.shield, 0.0, 1.0)
		_canvas.draw_rect(shield, shield_color)


func _draw_number(camera: Camera3D, font: Font, number: Number) -> void:
	if camera.is_position_behind(number.at) or number.amount < 0.05:
		return
	var part := number.age / shown_seconds
	var text := _short(number.amount)
	var size := weak_font_size if number.is_weak else font_size
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# Fast at first, then slower.
	var at := camera.unproject_position(number.at) \
			+ Vector2(number.aside - width * 0.5, -14.0 - rise * (1.0 - pow(1.0 - part, 2.0)))
	var color := number.color
	color.a = clampf((1.0 - part) * 3.0, 0.0, 1.0)
	_canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5,
			Color(0.0, 0.0, 0.0, 0.8 * color.a))
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Just above `enemy`'s head, where it is drawn right now.
func _over(enemy: Enemy) -> Vector3:
	return enemy.get_global_transform_interpolated() * Vector3(0.0, enemy.head_height, 0.0)


## "0.6", "24", "1.3k".
static func _short(amount: float) -> String:
	if amount < 9.95:
		return str(snappedf(amount, 0.1)).trim_suffix(".0")
	if amount < 1000.0:
		return str(roundi(amount))
	return "%sk" % str(snappedf(amount / 1000.0, 0.1)).trim_suffix(".0")


## One number on its way up.
class Number:
	## In the world, so it stays put when the camera moves.
	var at: Vector3
	var aside: float
	var amount := 0.0
	var age := 0.0
	var color: Color
	var is_weak: bool
