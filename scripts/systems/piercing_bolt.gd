class_name PiercingBolt
extends Node3D

signal hit(enemy: Enemy, count: int)

## Cells per second.
@export var speed: float = 8.0
## Radius it hits within, in cells.
@export var hit_radius_cells: float = 0.4

var cell_length := 1.0
var damage := 0.0
var source: TowerTally
var direction := Vector3.FORWARD
var reach := 1.0
var starts_clear := false

var _travelled := 0.0
var _hit: Dictionary[int, bool] = {}
var _hit_before := 0
var _turned_by: Array[Deflector] = []
var _climb := 0.0
var _level_over := 1.0


func _ready() -> void:
	look_at(global_position + direction, Vector3.UP)
	if not starts_clear:
		for enemy in _enemies_near(_flat_position()):
			_hit[enemy.get_instance_id()] = true


func level_with(climb: float, distance: float) -> void:
	_climb = climb
	_level_over = maxf(distance, 0.01)


func _physics_process(delta: float) -> void:
	var step := minf(speed * cell_length * delta, reach - _travelled)
	var before := _flat_position()
	var level_left := maxf(_level_over - _travelled, 0.0)
	global_position += direction * step + Vector3.UP * _climb * minf(step, level_left) / _level_over
	_travelled += step
	for enemy in _enemies_near(before):
		if not _hit.has(enemy.get_instance_id()):
			var count := _hit.size() - _hit_before
			_hit[enemy.get_instance_id()] = true
			if damage > 0.0:
				enemy.take_damage(damage, Damage.Type.PIERCE, true, source)
			hit.emit(enemy, count)
	_meet_deflectors(before)
	if _travelled >= reach:
		queue_free()


func _meet_deflectors(before: Vector2) -> void:
	for node in get_tree().get_nodes_in_group(Deflector.GROUP):
		var plate := node as Deflector
		var middle := Vector2(plate.global_position.x, plate.global_position.z)
		var nearest := Geometry2D.get_closest_point_to_segment(middle, before, _flat_position())
		if _turned_by.has(plate) or nearest.distance_to(middle) > plate.catches_within * cell_length:
			continue
		_turned_by.append(plate)
		var turned := plate.turned(direction)
		if turned == Vector3.ZERO:
			continue
		direction = turned
		global_position = Vector3(middle.x, global_position.y, middle.y)
		look_at(global_position + direction, Vector3.UP)
		_travelled = 0.0
		_level_over = 0.01
		reach = plate.sends_on * cell_length
		_hit_before = _hit.size()
		return


func _flat_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func _enemies_near(before: Vector2) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var radius := hit_radius_cells * cell_length
	var here := _flat_position()
	for enemy in Enemy.all():
		var at := Vector2(enemy.global_position.x, enemy.global_position.z)
		if Geometry2D.get_closest_point_to_segment(at, before, here).distance_to(at) <= radius:
			near.append(enemy)
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return before.distance_squared_to(Vector2(a.global_position.x, a.global_position.z)) \
				< before.distance_squared_to(Vector2(b.global_position.x, b.global_position.z)))
	return near
