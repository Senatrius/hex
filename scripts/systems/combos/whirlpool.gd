class_name Whirlpool
extends ChargedCombo
## Four pontoons in a horseshoe round a water cell, with the road (a bridge,
## most likely) along the open side. The water in the middle turns faster and
## faster, then opens: it holds and wears down everyone near it, and swallows
## those the pontoons could drag under. Fliers and bosses don't go down.

## Seconds it stays open.
@export var open_seconds: float = 4.0
## How far it reaches from its middle, in cells.
@export var reach_cells: float = 1.7
## Seconds' worth of the pontoons' damage it does while open.
@export var power_seconds: float = 7.0
## Seconds a body takes to go down.
@export var swallow_seconds: float = 0.9

@export_group("Look")
## A flat disc of radius 1 on the water, with a ShaderMaterial that has
## `strength` (0 to 1) and `turn` (how far it has turned).
@export var whirl: MeshInstance3D
@export var whirl_cells: float = 0.95

const TICK := 0.2

var _towers: Array[Tower] = []
var _middle := Vector3.ZERO
var _open_left := 0.0
var _tick := 0.0
var _turn := 0.0
var _strength := 0.0
var _material: ShaderMaterial


func _ready() -> void:
	_towers = formation.members()
	var core := formation.core
	var hex: Vector2i = formation.cells.find_key(FormationSlot.Need.WATER)
	var spot := core.grid.axial_to_world(hex)
	spot.y = core.grid.water_y + 0.02 * core.grid.hex_size
	_middle = core.map_transform * spot
	whirl.global_position = _middle
	whirl.scale = Vector3(1.0, 1.0, 1.0) * whirl_cells * core.cell_length
	_material = whirl.get_active_material(0).duplicate() as ShaderMaterial
	whirl.material_override = _material
	_show_charge(0.0)


func _physics_process(delta: float) -> void:
	super(delta)
	if _open_left > 0.0:
		charge = 0.0
		_open_left -= delta
		_tick -= delta
		if _tick <= 0.0:
			_tick += TICK
			_pull()


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Open for", "%s s" % _short(open_seconds)],
		["Damage", "%d to each" % roundi(damage_per_second(formation.members()) * power_seconds)],
		["Reach", "%s hexes" % _short(reach_cells)],
	] as Array[PackedStringArray])
	return rows


func targets() -> Array[Enemy]:
	return enemies_near(_middle, reach_cells, false)


func _let_go() -> void:
	_open_left = open_seconds
	_tick = 0.0


func _pull() -> void:
	var hurt := damage_per_second(_towers) * power_seconds * TICK / open_seconds
	for enemy in targets():
		if not enemy.is_alive():
			continue
		enemy.slow(0.0, TICK * 1.5)
		if not enemy.boss and _towers.any(
				func(tower: PontoonTower) -> bool: return tower.can_execute(enemy)):
			formation.tally.record(enemy.health)
			formation.tally.kills += 1
			enemy.swallow(_middle, swallow_seconds)
		else:
			enemy.take_damage(hurt, Damage.Type.NONE, false, formation.tally)


func _show_charge(delta: float) -> void:
	var wanted := 1.0 if _open_left > 0.0 else charge * 0.55
	_strength = move_toward(_strength, wanted, delta * 1.5)
	_turn += delta * lerpf(0.4, 7.0, _strength)
	_material.set_shader_parameter(&"strength", _strength)
	_material.set_shader_parameter(&"turn", _turn)
