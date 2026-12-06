class_name HealthBonusMod
extends TowerMod
## The tower does `factor` times its damage to enemies below (or, with
## `when_above`, above) `threshold` of their full health: finishing off the
## wounded, or opening on the fresh.

## Share of full health.
@export_range(0.0, 1.0, 0.05) var threshold: float = 0.3
## Counts enemies above the threshold instead of below it.
@export var when_above: bool = false
@export var factor: float = 3.0


func damage_multiplier(_tower: Tower, target: Enemy) -> float:
	if target == null or target.max_health <= 0.0:
		return 1.0
	var share := target.health / target.max_health
	var counts := share > threshold if when_above else share < threshold
	return factor if counts else 1.0
