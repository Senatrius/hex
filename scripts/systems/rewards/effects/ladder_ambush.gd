class_name LadderAmbush
extends RewardEffect
## Enemies climbing a ladder take more damage from everything (see
## Enemy.climbing_damage_factor), so cliffs become places to kill them.

@export var damage_factor: float = 2.0


func _ready() -> void:
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		_arm(node as Enemy)
	system.wave_spawner.enemy_spawned.connect(_arm)


func stop() -> void:
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		(node as Enemy).climbing_damage_factor = 1.0


func _arm(enemy: Enemy) -> void:
	if enemy != null:
		enemy.climbing_damage_factor = maxf(enemy.climbing_damage_factor, damage_factor)
