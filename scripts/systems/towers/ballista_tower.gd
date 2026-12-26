class_name BallistaTower
extends Tower
## Ballista: its bolts go through everything between it and the end of its
## line, a little weaker for each enemy already hit. Best looking down a
## straight stretch of road.

@export_group("Bolt")
## The bolt (a scene with a PiercingBolt root).
@export var bolt_scene: PackedScene
## Each enemy a bolt goes through takes this share of what the one before did.
@export_range(0.1, 1.0, 0.05) var pierce_falloff: float = 0.65
## Gap between bolts fired together, in cells.
@export var bolt_spacing: float = 0.16
@export_group("")


func _attack() -> bool:
	var shots := shots_per_volley()
	var targets := find_targets(shots)
	if targets.is_empty():
		return false
	for i in shots:
		_shoot(targets[i % targets.size()], (i - (shots - 1) * 0.5) * bolt_spacing)
	_note_shots(targets)
	return true


## Sends a bolt through `target`, `aside` cells to the side of the muzzle.
func _shoot(target: Enemy, aside: float) -> void:
	_aim_at(target)
	var from := muzzle_position()
	var to := target.aim_point() - from
	var flat := Vector3(to.x, 0.0, to.z)
	var bolt := bolt_scene.instantiate() as PiercingBolt
	bolt.cell_length = cell_length
	bolt.direction = flat.normalized()
	bolt.reach = bolt_reach() * cell_length
	bolt.starts_clear = true
	bolt.level_with(to.y, flat.length())
	bolt.hit.connect(_on_bolt_hit)
	bolt.position = get_parent().global_transform.affine_inverse() \
			* (from + bolt.direction.cross(Vector3.UP) * aside * cell_length)
	get_parent().add_child(bolt)


## How far a bolt flies, in cells: to the far edge of its last cell, and on by
## whatever its mods add.
func bolt_reach() -> float:
	var cells := reach_pattern().reach + 0.5
	for mod in mods:
		cells += mod.extra_flight_cells()
	return cells


## `count` enemies were hit before this one.
func _on_bolt_hit(enemy: Enemy, count: int) -> void:
	var at := enemy.aim_point()
	enemy.take_damage(shot_damage(enemy) * pow(pierce_falloff, count), damage_type,
			true, tally)
	for mod in mods:
		mod.on_shot_landed(self, at)


func stat_rows() -> Array[PackedStringArray]:
	var rows := super()
	rows.append(["To each one behind", "%d%%" % roundi(pierce_falloff * 100.0)])
	return rows
