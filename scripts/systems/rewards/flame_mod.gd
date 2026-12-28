class_name FlameMod
extends TowerMod
## Changes how flames burn. A FlameTower looks for these among its mods.

## Every second an enemy stays in a tower's flames adds this share of their
## damage, up to `most_heat` times as much in all.
@export_range(0.0, 3.0, 0.05) var heat_per_second: float = 0.0
@export_range(1.0, 10.0, 0.1) var most_heat: float = 4.0
