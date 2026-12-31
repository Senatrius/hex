class_name Sluice
extends RoadWork

@export_range(0.1, 1.0, 0.05) var speed_factor: float = 0.6
@export var wet_seconds: float = 6.0


func _meet(enemy: Enemy) -> bool:
	enemy.wade(speed_factor, wet_seconds)
	return true
