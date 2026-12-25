class_name SnareLines
extends RoadWork
## Lines strung over the road: fliers tangle in them and stay on the ground
## for a while, where everything can reach them.

@export var grounded_seconds: float = 6.0
@export var fall_damage_share: float = 0.1


func _meet(enemy: Enemy) -> bool:
	if enemy.bring_down(grounded_seconds):
		enemy.take_damage(enemy.max_health * fall_damage_share, Damage.Type.NONE, false)
	return true
