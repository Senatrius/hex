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


## Cells `tower`'s bolts fly on past the end of its line (a BallistaTower's).
func extra_flight_cells() -> float:
	return 0.0


## Whether lightning jumping to `enemy` costs `tower` (a ChainTower) none of
## its jumps.
func is_free_jump(_tower: Tower, _enemy: Enemy) -> bool:
	return false


## What it adds to the share of its damage a ChainTower's lightning keeps with
## every jump. Any of it also lets lightning get stronger than it started.
func jump_gain() -> float:
	return 0.0


## `tower` (a ChainTower) struck `struck`, the first of them for `power`.
## Returns the other enemies this hit too, for the tower to show it.
func on_lightning(_tower: Tower, _struck: Array[Enemy], _power: float) -> Array[Enemy]:
	return []


## How much harder a RollerTower's boulder hits after every enemy it rolls
## over, as a part of its damage.
func boulder_gain() -> float:
	return 0.0


## Road cells a RollerTower's boulder may roll in all, as long as the road
## doesn't go uphill (0: no further than usual).
func rolls_on_cells() -> int:
	return 0
