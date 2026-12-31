class_name LookoutPost
extends RoadWork

@export var point: LookoutPoint


func _ready() -> void:
	point.hex = hex


func _physics_process(_delta: float) -> void:
	pass
