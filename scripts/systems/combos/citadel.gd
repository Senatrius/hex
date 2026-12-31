class_name Citadel
extends ComboEffect

const CHANGES := &"citadel"
const LOOK_INTERVAL := 0.1

## Cells further every tower reaches.
@export var extra_reach: int = 2
## What the marked enemy takes, as a multiple of normal.
@export var exposure: float = 1.2

@export_group("Look")
@export var laser_color: Color = Color(1.0, 0.25, 0.15)

var target: Enemy

var _sniper: Tower
var _look_in := 0.0
var _laser: Beam


func _ready() -> void:
	_sniper = formation.core
	var further := StatChange.new()
	further.property = &"extra_reach"
	further.op = StatChange.Op.ADD
	further.amount = extra_reach
	for tower in formation.members():
		tower.set_outside_changes(CHANGES, [further] as Array[StatChange])
	_laser = Beam.new()
	add_child(_laser)


func facts() -> Array[PackedStringArray]:
	return [
		["Reach", "+%d hexes for all" % extra_reach],
		["Marked enemy", "takes +%d%%" % roundi((exposure - 1.0) * 100.0)],
	]


func _physics_process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_INTERVAL
	if not _can_reach(target):
		_choose()
	if target != null:
		target.mark(LOOK_INTERVAL * 4.0)
		target.expose(exposure, LOOK_INTERVAL * 4.0)


func _can_reach(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and enemy.is_alive() and formation.members().any(
			func(tower: Tower) -> bool: return tower.target_cells().has(enemy.cell))


func _choose() -> void:
	target = null
	for tower in formation.members():
		for enemy in tower.enemies_in_range():
			if target == null or TargetOrder.comes_first(_sniper.target_order, enemy, target,
					_sniper.global_position):
				target = enemy
	for tower in formation.members():
		tower.focus = target
	if target != null:
		_laser.flash(_sniper.muzzle_position(), target.aim_point(), laser_color, 0.03 * _sniper.cell_length, 0.35)


func _stop() -> void:
	set_physics_process(false)
	for tower in formation.members():
		if is_instance_valid(tower):
			tower.focus = null
			tower.set_outside_changes(CHANGES, [] as Array[StatChange])
	visible = false
