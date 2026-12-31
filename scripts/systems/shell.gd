class_name Shell
extends Projectile

## How high the arc rises above the straight line, per world unit flown.
@export var arc_ratio: float = 0.35

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight_time := 0.0
var _time := 0.0


func lob(to: Vector3, p_damage: float, p_splash_radius: float) -> void:
	damage = p_damage
	splash_radius = p_splash_radius
	_from = global_position
	_to = to
	_flight_time = maxf(_from.distance_to(_to) / (speed * cell_length), 0.05)


func launch(target: Enemy, p_damage: float, p_splash_radius: float = 0.0) -> void:
	_target = target
	damage = p_damage
	splash_radius = p_splash_radius
	_from = global_position
	_to = target.global_position
	for i in 2:
		_flight_time = _from.distance_to(_to) / (speed * cell_length)
		_to = target.position_after(_flight_time)
	_flight_time = maxf(_flight_time, 0.05)


func _physics_process(delta: float) -> void:
	_time += delta
	var t := minf(_time / _flight_time, 1.0)
	var height := _from.distance_to(_to) * arc_ratio
	var before := global_position
	global_position = _from.lerp(_to, t) + Vector3.UP * (4.0 * height * t * (1.0 - t))
	_face(global_position - before)
	if t >= 1.0:
		_land(_to)
