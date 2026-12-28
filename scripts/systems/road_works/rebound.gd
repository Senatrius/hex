class_name Rebound
extends RoadWork
## A sprung wall of logs: a boulder that reaches it is thrown back the way it
## came and rolls over everyone a second time. Enemies climb through.

## What gives when a boulder hits it.
@export var wall: Node3D


func _physics_process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(RollingBoulder.GROUP):
		var boulder := node as RollingBoulder
		var gap := boulder.global_position - global_position
		if Vector2(gap.x, gap.z).length() <= trigger_cells * cell_length() and boulder.turn_back():
			_give()


func _give() -> void:
	if wall == null:
		return
	var tween := create_tween()
	tween.tween_property(wall, "scale", Vector3(1.0, 0.7, 1.5), 0.06)
	tween.tween_property(wall, "scale", Vector3.ONE, 0.45) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
