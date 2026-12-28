class_name SniperMod
extends TowerMod
## Changes how snipers shoot. A SniperTower looks for these among its mods.

## Shots go through everyone on their line, out to the end of its reach.
@export var goes_through: bool = false
## A shot that kills lets it shoot again at once, this many times in a row at
## most.
@export_range(0, 20) var quick_shots: int = 0
