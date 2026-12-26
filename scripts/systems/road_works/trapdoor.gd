class_name Trapdoor
extends RoadWork
## Swallows whoever steps on it, however tough, then takes a while to close
## again. Bosses are too big for it.

@export var every: float = 12.0
@export var fall_seconds: float = 0.45
## The two halves, hinged at their own origins, opening opposite ways.
@export var left: Node3D
@export var right: Node3D

var _wait := 0.0


func is_ready() -> bool:
	return _wait <= 0.0


func reset() -> void:
	super()
	_wait = 0.0
	_swing(false)


func _physics_process(delta: float) -> void:
	if not is_ready():
		_wait -= delta
		if is_ready():
			_swing(false)
		return
	super(delta)


func _meet(enemy: Enemy) -> bool:
	if enemy.boss or not is_ready():
		return false
	_wait = every
	_swing(true)
	enemy.swallow(global_position, fall_seconds)
	return true


func _swing(open: bool) -> void:
	if left == null or right == null:
		return
	var angle := 1.35 if open else 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(left, "rotation:z", -angle, 0.15 if open else 0.5)
	tween.tween_property(right, "rotation:z", angle, 0.15 if open else 0.5)
