class_name NetDrape
extends MeshInstance3D

## Seconds it takes to spread, lies there, and fades.
@export var spread_seconds: float = 0.12
@export var lie_seconds: float = 0.7
@export var fade_seconds: float = 0.3
## Height of the dome, as a share of its radius.
@export var height_share: float = 0.35

var radius := 1.0


func _ready() -> void:
	var full := Vector3(radius, radius * height_share, radius)
	scale = full * 0.2
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	var tween := create_tween()
	tween.tween_property(self, "scale", full, spread_seconds).set_ease(Tween.EASE_OUT)
	tween.tween_interval(lie_seconds)
	tween.tween_property(self, "transparency", 1.0, fade_seconds)
	tween.tween_callback(queue_free)
