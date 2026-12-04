class_name Enemy
extends Node3D
## Walks a route from a spawn point to the camp. The route is a Curve3D in the
## parent node's space (see RoadNetwork.route_curve()). Its look lives in
## enemy.tscn, so the art can change without touching this script.

signal reached_camp(enemy: Enemy)
signal died(enemy: Enemy)

@export var max_health: float = 10.0
## Movement speed, in cells per second.
@export var speed: float = 1.0
## Health the camp loses when this enemy reaches it.
@export var camp_damage: int = 1

var health: float
var route: Curve3D
## How far along the route this enemy has walked, in world units.
var distance := 0.0

## World units per cell, to turn `speed` into world units per second.
var _cell_length := 1.0
var _done := false


func _ready() -> void:
	health = max_health


## Puts the enemy at the start of `route`. `cell_length` is the distance
## between two neighbouring cell centres.
func start(p_route: Curve3D, cell_length: float) -> void:
	route = p_route
	_cell_length = cell_length
	distance = 0.0
	_move()


func _process(delta: float) -> void:
	if route == null or _done:
		return
	distance += speed * _cell_length * delta
	if distance >= route.get_baked_length():
		_done = true
		reached_camp.emit(self)
		queue_free()
		return
	_move()


func take_damage(amount: float) -> void:
	if _done:
		return
	health -= amount
	if health <= 0.0:
		_done = true
		died.emit(self)
		queue_free()


func _move() -> void:
	var here := route.sample_baked(distance)
	var ahead := route.sample_baked(minf(distance + 0.1, route.get_baked_length()))
	position = here
	# Face the way it walks, staying upright on steps.
	var facing := Vector3(ahead.x - here.x, 0.0, ahead.z - here.z)
	if facing.length_squared() > 0.000001:
		basis = Basis.looking_at(facing)
