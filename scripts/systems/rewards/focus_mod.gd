class_name FocusMod
extends TowerMod
## Every shot in a row at the same enemy hits harder than the last.

## Damage each shot in a row adds, as a share of the first one's.
@export_range(0.0, 1.0, 0.01) var per_shot: float = 0.15
## The most it can add up to.
@export_range(0.0, 10.0, 0.1) var most: float = 1.5


func damage_multiplier(tower: Tower, target: Enemy) -> float:
	return 1.0 + minf(tower.shots_in_a_row(target) * per_shot, most)
