class_name StormRod
extends RoadWork
## A rod beside the road that draws the lightning of towers near it (see
## LightningRod, its tip).

@export var rod: LightningRod


func _physics_process(_delta: float) -> void:
	# Nobody sets it off by walking. It moves when the road bends differently.
	rod.hex = hex
	rod.foot = global_position
	rod.cell_length = cell_length()
