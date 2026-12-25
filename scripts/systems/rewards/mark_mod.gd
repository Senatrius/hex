class_name MarkMod
extends TowerMod
## Marks the enemy each shot hits (see Enemy.mark()): while it is marked it
## takes more damage from everything.

@export var seconds: float = 5.0
## What it takes, as a multiple of normal.
@export var exposure: float = 1.3
## Radius around the landing point that is marked, in cells.
@export var radius_cells: float = 0.15


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	var centre := Vector2(point.x, point.z)
	for node in tower.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and centre.distance_to(Vector2(
				enemy.global_position.x, enemy.global_position.z)) <= radius_cells * tower.cell_length:
			enemy.mark(seconds)
			enemy.expose(exposure, seconds)
