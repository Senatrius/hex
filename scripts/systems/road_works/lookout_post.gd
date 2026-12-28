class_name LookoutPost
extends RoadWork
## A lookout beside the road who points out enemies to every sniper on the
## island (see LookoutPoint).

@export var point: LookoutPoint


func _ready() -> void:
	point.hex = hex


func _physics_process(_delta: float) -> void:
	# Nobody sets it off by walking.
	pass
