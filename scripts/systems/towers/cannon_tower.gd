class_name CannonTower
extends Tower
## Cannon: slow shells that burst among a squad. Whoever is right where one
## lands is knocked back down the road.

@export_group("Blast")
## Cells the enemies at the centre are knocked back, and how near the centre
## that is, in cells.
@export var knock_cells: float = 0.6
@export var knock_radius_cells: float = 0.3
@export_group("")


func _fire(target: Enemy) -> Projectile:
	var shell := super(target)
	shell.landed.connect(_on_shell_landed)
	return shell


func _on_shell_landed(point: Vector3) -> void:
	var centre := Vector2(point.x, point.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and (hits_fliers or not enemy.flying) \
				and centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) \
				<= knock_radius_cells * cell_length:
			enemy.knock_back(knock_cells)
