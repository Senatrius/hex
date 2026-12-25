class_name BrandingStones
extends RoadWork
## Marks everyone who walks between them: they take more damage from
## everything for a while.

@export var exposure: float = 1.25
@export var seconds: float = 6.0
## Flares up when someone walks through.
@export var runes: Node3D


func _meet(enemy: Enemy) -> bool:
	enemy.expose(exposure, seconds)
	enemy.mark(seconds)
	if runes != null:
		runes.scale = Vector3.ONE * 1.35
		create_tween().tween_property(runes, "scale", Vector3.ONE, 0.4)
	return true
