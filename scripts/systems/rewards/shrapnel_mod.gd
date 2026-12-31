class_name ShrapnelMod
extends TowerMod

@export_range(1, 10) var fragments: int = 3
@export var damage_factor: float = 0.4
## How far fragments fly from the landing point, in cells.
@export var radius_cells: float = 1.5


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	var splash := tower.splash_cells * tower.cell_length
	var centre := Vector2(point.x, point.z)
	var near: Array = []
	for enemy in Enemy.near(point, radius_cells * tower.cell_length):
		var gap := centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z))
		if gap > splash:
			near.append([gap, enemy])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for pair: Array in near.slice(0, fragments):
		(pair[1] as Enemy).take_damage(tower.damage * damage_factor, Damage.Type.CRUSH,
				true, tower.tally)
