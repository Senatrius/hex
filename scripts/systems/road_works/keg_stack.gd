class_name KegStack
extends RoadWork

@export var keg: PowderKeg


func _ready() -> void:
	keg.cell_length = cell_length()


func reset() -> void:
	super()
	keg.refill()


func _physics_process(_delta: float) -> void:
	pass
