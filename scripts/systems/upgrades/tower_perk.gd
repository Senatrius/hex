class_name TowerPerk
extends Resource

@export var display_name: String = ""
@export_multiline var description: String = ""
## Only offered to towers that took this one before. None: always.
@export var needs: TowerPerk
## Applied once, in order, after level growth.
@export var changes: Array[StatChange] = []
## A behaviour the tower gets for good (see TowerMod).
@export var mod: TowerMod
## Resources it swaps on the tower, by property (a sprayer's liquid, say).
@export var swaps: Dictionary[StringName, Resource] = {}
## Replaces the tower's target pattern (for more reach, say).
@export var pattern: TargetPattern
