class_name CannonMod
extends TowerMod
## Changes what shells do. A CannonTower looks for these among its mods.

## Times a shell skips on after landing, to the next road cell the way it was
## flying, bursting again each time.
@export_range(0, 5) var skips: int = 0
## Length of a skip where there is no road that way, in cells.
@export_range(0.5, 4.0, 0.1) var skip_cells: float = 1.2
## Every burst does this share of the damage of the one before.
@export_range(0.1, 1.0, 0.05) var skip_share: float = 0.6
