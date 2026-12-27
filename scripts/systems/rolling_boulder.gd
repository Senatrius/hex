class_name RollingBoulder
extends Node3D
## A boulder a RollerTower sends along the road: it rolls the route once,
## hitting every enemy it passes once, then sinks away. Below where it started
## it is faster and hits harder, above it slower and softer. Its look lives in
## rolling_boulder.tscn: a unit-radius ball, scaled to `radius_cells`.

## Damage and speed it gains for every level below its start, and loses for
## every level above, as a part of them, within these limits.
const FORCE_PER_LEVEL := 0.1
const LEAST_FORCE := 0.5
const MOST_FORCE := 2.0

## Cells per second on level ground.
@export var speed: float = 5.0
## Its radius, and how close an enemy must be to be hit, in cells.
@export var radius_cells: float = 0.3
## The ball to scale and spin.
@export var ball: Node3D

## Set by the tower before it enters the tree. The route is in map space.
var route: Curve3D
var map_transform := Transform3D.IDENTITY
var cell_length := 1.0
var damage := 0.0
## Height of one level, in map space. 0: slopes don't matter.
var level_height := 0.0
## The tally of the tower it comes from, or null.
var source: TowerTally
## Seconds each enemy hit is held in place.
var stagger_seconds := 0.0
## Cells each enemy hit is knocked back down the road.
var knockback_cells := 0.0
## Speed of enemies hit, as a share of normal (1 = no slow), for slow_seconds.
var slow_factor := 1.0
var slow_seconds := 0.0

var _travelled := 0.0
var _hit: Dictionary[Enemy, bool] = {}
var _sinking := 0.0


func _ready() -> void:
	if ball != null:
		# Built one unit across its radius; its scene scale multiplies on top.
		ball.scale *= radius_cells * cell_length
	_place()


func _physics_process(delta: float) -> void:
	if route == null:
		queue_free()
		return
	var length := route.get_baked_length()
	if _travelled >= length:
		# Sinks into the ground at the end, then goes.
		_sinking += delta
		global_position.y -= radius_cells * cell_length * delta * 2.0
		if _sinking > 0.6:
			queue_free()
		return
	var step := speed * sqrt(force_at(_travelled)) * cell_length * delta
	_travelled = minf(_travelled + step, length)
	_place()
	if ball != null:
		# Rolls forward (-Z) about its own sideways axis.
		ball.rotate(Vector3.RIGHT, -step / maxf(radius_cells * cell_length, 0.001))
	_hit_enemies()


## What its damage is multiplied by after coming `drop` levels down.
static func force_after(drop: float) -> float:
	return clampf(1.0 + drop * FORCE_PER_LEVEL, LEAST_FORCE, MOST_FORCE)


## The same after `travelled` of its route.
func force_at(travelled: float) -> float:
	if level_height <= 0.0:
		return 1.0
	return force_after((route.sample_baked(0.0).y - route.sample_baked(travelled).y) / level_height)


func _place() -> void:
	var here := route.sample_baked(_travelled)
	var ahead := route.sample_baked(minf(_travelled + 0.1, route.get_baked_length()))
	var up := map_transform.basis.y.normalized()
	global_position = map_transform * here + up * radius_cells * cell_length
	var heading := map_transform.basis * (ahead - here)
	heading.y = 0.0
	if heading.length_squared() > 0.000001:
		# The ball's own spin is its local transform, so turning this node keeps it.
		global_basis = Basis.looking_at(heading)


func _hit_enemies() -> void:
	var reach := radius_cells * cell_length * 1.5
	var here := Vector2(global_position.x, global_position.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying or _hit.has(enemy):
			continue
		if here.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) <= reach:
			_hit[enemy] = true
			if knockback_cells > 0.0:
				enemy.slide_back(knockback_cells)
			if stagger_seconds > 0.0:
				enemy.slow(0.0, stagger_seconds)
			if slow_factor < 1.0:
				enemy.slow(slow_factor, slow_seconds)
			enemy.take_damage(damage * force_at(_travelled), Damage.Type.CRUSH, true, source)
