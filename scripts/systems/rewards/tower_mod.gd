class_name TowerMod
extends Resource
## Changes how a tower shoots, for the rest of the island. Rewards hand mods to
## towers (see TowerReward); a tower asks its mods as it fires. Each kind of
## change is a script extending this one, overriding the hooks it needs.
## Mods are shared between towers, so they must not keep per-tower state.


## Extra projectiles each shot fires, on top of Tower.targets_per_shot.
func extra_targets() -> int:
	return 0


## Called when one of `tower`'s projectiles lands at `point` (global space).
func on_shot_landed(_tower: Tower, _point: Vector3) -> void:
	pass


## Multiplies the damage `tower`'s shot does to `target`, decided as it fires
## (splash from that shot gets the same factor).
func damage_multiplier(_tower: Tower, _target: Enemy) -> float:
	return 1.0


## Whether `tower` should shoot `enemy` before others in its cells. Preferred
## enemies come first; ties go to the one furthest along, as usual.
func prefers(_tower: Tower, _enemy: Enemy) -> bool:
	return false
