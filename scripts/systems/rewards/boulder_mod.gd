class_name BoulderMod
extends TowerMod
## Changes how boulders roll.

## How much harder a boulder hits after every enemy it rolls over.
@export_range(0.0, 1.0, 0.05) var gain: float = 0.0
## Road cells it may roll in all while the road doesn't go uphill (0: no
## further than usual).
@export_range(0, 60) var rolls_on: int = 0


func boulder_gain() -> float:
	return gain


func rolls_on_cells() -> int:
	return rolls_on
