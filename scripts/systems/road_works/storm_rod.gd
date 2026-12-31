class_name StormRod
extends RoadWork

@export var rod: LightningRod


func _physics_process(_delta: float) -> void:
	rod.hex = hex
	rod.foot = global_position
	rod.cell_length = cell_length()
