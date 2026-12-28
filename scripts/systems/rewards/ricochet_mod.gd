class_name RicochetMod
extends TowerMod
## Shots that land near a spot fly on to other enemies there (see IronPost).

## The spot (global space) and how near it, in world units.
var at := Vector3.ZERO
var radius := 1.0
## How many more enemies each shot flies on to, how far they may be from where
## it landed, in world units, and what it does to them.
var bounces := 2
var bounce_reach := 1.0
var damage_share := 0.5


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if _flat(point - at) > radius:
		return
	var near: Array[Enemy] = []
	for node in tower.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and _flat(enemy.global_position - point) <= bounce_reach:
			near.append(enemy)
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return _flat(a.global_position - point) < _flat(b.global_position - point))
	# The nearest is the one it has just hit, unless that died of it.
	if not near.is_empty() and _flat(near[0].global_position - point) < tower.cell_length * 0.1:
		near.pop_front()
	for enemy: Enemy in near.slice(0, bounces):
		var shot := tower.projectile_scene.instantiate() as Projectile
		tower.get_parent().add_child(shot)
		shot.global_position = point
		shot.cell_length = tower.cell_length
		shot.damage_type = tower.damage_type
		shot.source = tower.tally
		shot.launch(enemy, tower.shot_damage(enemy) * damage_share)


static func _flat(gap: Vector3) -> float:
	return Vector2(gap.x, gap.z).length()
