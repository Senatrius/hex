class_name ExtraShotMod
extends TowerMod
## Every shot fires more projectiles, each at a different enemy (with fewer
## enemies in range, the spare ones go round again from the best).

@export_range(1, 5) var extra: int = 1


func extra_targets() -> int:
	return extra
