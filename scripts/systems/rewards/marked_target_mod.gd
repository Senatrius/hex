class_name MarkedTargetMod
extends TowerMod
## The tower shoots marked enemies (see Enemy.mark()) first, and does
## `damage_factor` times its damage to them. Used by the Mark combo.

@export var damage_factor: float = 2.0
## Whether it picks marked enemies over others in its cells.
@export var prefer_marked: bool = true


func damage_multiplier(_tower: Tower, target: Enemy) -> float:
	return damage_factor if target != null and target.is_marked() else 1.0


func prefers(_tower: Tower, enemy: Enemy) -> bool:
	return prefer_marked and enemy.is_marked()
