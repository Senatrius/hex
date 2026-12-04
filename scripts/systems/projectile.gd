class_name Projectile
extends Node3D
## Flies at an enemy and damages it on arrival. It keeps homing while the enemy
## lives; if the enemy dies first, it finishes its flight to the last spot it
## aimed at and disappears. Its look lives in projectile.tscn.

## World units per second.
@export var speed: float = 10.0

var damage := 0.0

var _target: Enemy
var _aim := Vector3.ZERO


func launch(target: Enemy, p_damage: float) -> void:
	_target = target
	damage = p_damage
	_aim = target.aim_point()


func _process(delta: float) -> void:
	if _target_alive():
		_aim = _target.aim_point()
	var to_aim := _aim - global_position
	var step := speed * delta
	if to_aim.length() <= step:
		if _target_alive():
			_target.take_damage(damage)
		queue_free()
		return
	global_position += to_aim.normalized() * step


func _target_alive() -> bool:
	return is_instance_valid(_target) and _target.is_alive()
