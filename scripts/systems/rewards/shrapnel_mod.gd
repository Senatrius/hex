class_name ShrapnelMod
extends TowerMod
## Each shot bursts where it lands: up to `fragments` enemies near the landing
## point but outside the shot's own splash each take `damage_factor` of the
## tower's damage, nearest first.

@export_range(1, 10) var fragments: int = 3
@export var damage_factor: float = 0.4
## How far fragments fly from the landing point, in cells.
@export var radius_cells: float = 1.5


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if not tower.is_inside_tree():
		return
	var reach := radius_cells * tower.cell_length
	var splash := tower.splash_cells * tower.cell_length
	var centre := Vector2(point.x, point.z)
	var near: Array = []  # [distance, enemy]
	for node in tower.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var gap := centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z))
		if gap > splash and gap <= reach:
			near.append([gap, enemy])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for pair: Array in near.slice(0, fragments):
		(pair[1] as Enemy).take_damage(tower.damage * damage_factor, Damage.Type.CRUSH,
				true, tower.tally)
