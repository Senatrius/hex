class_name LadderAmbush
extends RewardEffect

@export var damage_factor: float = 2.0


func _ready() -> void:
	for enemy in Enemy.all():
		_arm(enemy)
	system.wave_spawner.enemy_spawned.connect(_arm)


func stop() -> void:
	for enemy in Enemy.all():
		enemy.climbing_damage_factor = 1.0


func _arm(enemy: Enemy) -> void:
	enemy.climbing_damage_factor = maxf(enemy.climbing_damage_factor, damage_factor)
