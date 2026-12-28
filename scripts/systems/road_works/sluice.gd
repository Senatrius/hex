class_name Sluice
extends RoadWork
## Lets water over the road: whoever wades through is slowed, and counts as over
## water for a while, so pontoons drag them under more easily (see
## Enemy.is_over_water()).

@export_range(0.1, 1.0, 0.05) var speed_factor: float = 0.6
@export var wet_seconds: float = 6.0


func _meet(enemy: Enemy) -> bool:
	enemy.wade(speed_factor, wet_seconds)
	return true
