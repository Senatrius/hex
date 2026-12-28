class_name KegStack
extends RoadWork
## Powder kegs beside the road: a cannon's shell landing near sets them off
## (see PowderKeg).

@export var keg: PowderKeg


func _ready() -> void:
	keg.cell_length = cell_length()


func reset() -> void:
	super()
	keg.refill()


func _physics_process(_delta: float) -> void:
	# Nobody sets it off by walking.
	pass
