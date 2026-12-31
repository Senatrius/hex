class_name RegionRule
extends Resource

## What it does, for the player ("Towers here: reach -1").
@export_multiline var description: String = ""
## Only in regions at least this many hexes big (a dense forest, not a copse).
@export_range(1, 100) var min_region_size: int = 1
## What it changes on towers standing there.
@export var changes: Array[StatChange] = []
