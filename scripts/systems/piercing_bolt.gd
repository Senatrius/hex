class_name PiercingBolt
extends Node3D
## A shot flying in a straight line, hitting every enemy it passes once: a
## ballista's bolt, or one flying on after another shot hit (see PierceMod;
## enemies near where it starts then count as already hit). Its look lives in
## piercing_bolt.tscn, pointing along -Z.

## It hit `enemy`, after `count` others.
signal hit(enemy: Enemy, count: int)

## Cells per second.
@export var speed: float = 8.0
## Radius it hits within, in cells.
@export var hit_radius_cells: float = 0.4

## Set by whoever spawns it, before it enters the tree.
var cell_length := 1.0
## What it does itself to each enemy. 0 leaves that to whoever listens to hit.
var damage := 0.0
## Of the tower it comes from; 0 if none (see Damage.level_factor()).
var tower_level := 0
## Unit direction it flies in, flat.
var direction := Vector3.FORWARD
## How far it flies, in world units.
var reach := 1.0
## Enemies near its start get hit too (nothing hit them before it).
var starts_clear := false

var _travelled := 0.0
var _hit: Dictionary[int, bool] = {}
## Rises (or sinks) this much over the first `_level_over` units, then flies
## level.
var _climb := 0.0
var _level_over := 1.0


func _ready() -> void:
	look_at(global_position + direction, Vector3.UP)
	if not starts_clear:
		for enemy in _enemies_near(_flat_position()):
			_hit[enemy.get_instance_id()] = true


## Brings it `climb` units up (down if negative) over its first `distance`.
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
			var count := _hit.size()
			_hit[enemy.get_instance_id()] = true
			if damage > 0.0:
				enemy.take_damage(damage, Damage.Type.PIERCE, true, tower_level)
			hit.emit(enemy, count)
	if _travelled >= reach:
		queue_free()


func _flat_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)


## Everyone it passed on its way here from `before`, nearest to that first.
func _enemies_near(before: Vector2) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var radius := hit_radius_cells * cell_length
	var here := _flat_position()
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			var at := Vector2(enemy.global_position.x, enemy.global_position.z)
			if Geometry2D.get_closest_point_to_segment(at, before, here).distance_to(at) <= radius:
				near.append(enemy)
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return before.distance_squared_to(Vector2(a.global_position.x, a.global_position.z)) \
				< before.distance_squared_to(Vector2(b.global_position.x, b.global_position.z)))
	return near
