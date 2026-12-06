class_name LandingSlowMod
extends TowerMod
## Slows (or stops, with a factor of 0) the enemies where each shot lands, such
## as a ballista bolt pinning its target.

## Speed while slowed, as a share of normal. 0 holds them in place.
@export_range(0.0, 1.0, 0.05) var factor: float = 0.0
@export var seconds: float = 0.75
## Radius around the landing point that is hit, in cells.
@export var radius_cells: float = 0.35


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if not tower.is_inside_tree():
		return
	var radius := radius_cells * tower.cell_length
	var centre := Vector2(point.x, point.z)
	for node in tower.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() \
				and centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) <= radius:
			enemy.slow(factor, seconds)
