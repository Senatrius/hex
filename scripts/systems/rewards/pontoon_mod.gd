class_name PontoonMod
extends TowerMod
## Changes whom pontoons drag under. A PontoonTower looks for these among its
## mods.

## How much more health an enemy may have left on road beside water: this many
## times as much, on top of what being over water does.
@export_range(1.0, 3.0, 0.05) var beside_water_factor: float = 1.0
## Each pontoon drags under from 1% more health for every this many enemies it
## has killed (0: it doesn't learn), up to `most_learnt`.
@export_range(0, 50) var kills_per_percent: int = 0
@export_range(0.0, 1.0, 0.05) var most_learnt: float = 0.25
