class_name DropGate
extends RoadWork
## A gate that comes up only now and then: enemies wait in front of it and go
## on in one tight bunch, which is what cannons and lightning like. Waiting
## counts as being held, so those with good footing push through.

## Seconds between two openings, and how long it stays open.
@export var every: float = 5.0
@export var open_seconds: float = 1.0
@export var bars: Node3D
## How far the bars go up.
@export var rise: float = 0.5

var _time := 0.0


func is_open() -> bool:
	return _time < open_seconds


func _physics_process(delta: float) -> void:
	var was_open := is_open()
	_time = fmod(_time + delta, every)
	if is_open() != was_open and bars != null:
		var tween := create_tween()
		tween.tween_property(bars, "position:y", rise if is_open() else 0.0,
				0.25 if is_open() else 0.12).set_trans(Tween.TRANS_QUAD)
	super(delta)


func _meet(enemy: Enemy) -> bool:
	if not is_open():
		enemy.slow(0.0, every - _time)
	return true
