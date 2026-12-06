class_name ClimbingBonusMod
extends TowerMod
## The tower does `factor` times its damage to enemies climbing a ladder.

@export var factor: float = 2.0


func damage_multiplier(_tower: Tower, target: Enemy) -> float:
	return factor if target != null and target.is_climbing() else 1.0
