class_name TowerMilestone
extends Resource
## A level where the player picks one of the choices instead of a plain
## level-up, for `cost_factor` times the plain price.

@export_range(2, 100) var level: int = 5
@export var choices: Array[TowerPerk] = []
@export var cost_factor: float = 3.0
