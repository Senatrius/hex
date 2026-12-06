class_name IgniteMod
extends TowerMod
## Sets the enemies where each shot lands on fire (see Enemy.ignite()), such
## as the Fire arrows combo's arrows.

@export var damage_per_second: float = 2.0
@export var seconds: float = 3.0
## Whether the fire spreads to other enemies on the same cell.
@export var spreads: bool = true
## Radius around the landing point that is set alight, in cells.
@export var radius_cells: float = 0.3


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if not tower.is_inside_tree():
		return
	var radius := radius_cells * tower.cell_length
	var centre := Vector2(point.x, point.z)
	for node in tower.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() \
				and centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) <= radius:
			enemy.ignite(damage_per_second, seconds, spreads)
