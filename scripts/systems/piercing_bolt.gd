class_name PiercingBolt
extends Node3D
## A shot flying on in a straight line after hitting its target (see PierceMod),
## hitting every enemy it passes once. Enemies near where it starts count as
## already hit, since the shot that spawned it just hit them. Its look lives in
## piercing_bolt.tscn, pointing along -Z.

## Cells per second.
@export var speed: float = 8.0
## Radius it hits within, in cells.
@export var hit_radius_cells: float = 0.4

## Set by whoever spawns it, before it enters the tree.
var cell_length := 1.0
var damage := 0.0
## Unit direction it flies in, flat.
var direction := Vector3.FORWARD
## How far it flies, in world units.
var reach := 1.0

var _travelled := 0.0
var _hit: Dictionary[Enemy, bool] = {}


func _ready() -> void:
	look_at(global_position + direction, Vector3.UP)
	for enemy in _enemies_near():
		_hit[enemy] = true


func _process(delta: float) -> void:
	var step := minf(speed * cell_length * delta, reach - _travelled)
	global_position += direction * step
	_travelled += step
	for enemy in _enemies_near():
		if not _hit.has(enemy):
			_hit[enemy] = true
			enemy.take_damage(damage, Damage.Type.PIERCE)
	if _travelled >= reach:
		queue_free()


func _enemies_near() -> Array[Enemy]:
	var near: Array[Enemy] = []
	var radius := hit_radius_cells * cell_length
	var here := Vector2(global_position.x, global_position.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			if here.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) <= radius:
				near.append(enemy)
	return near
