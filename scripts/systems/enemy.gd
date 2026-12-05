class_name Enemy
extends Node3D
## Walks a route from a spawn point to the camp. The route is a Curve3D in the
## parent node's space (see RoadNetwork.route_curve()). Its look lives in
## enemy.tscn, so the art can change without touching this script.

signal reached_camp(enemy: Enemy)
signal died(enemy: Enemy)

## Every living enemy is in this group, so towers can find them.
const GROUP := &"enemies"

@export var max_health: float = 10.0
## Movement speed, in cells per second.
@export var speed: float = 1.0
## Health the camp loses when this enemy reaches it.
@export var camp_damage: int = 1
## Gold the player earns for killing it.
@export var bounty: int = 1
## Where projectiles aim, above the enemy's feet.
@export var aim_height: float = 0.35

var health: float
var route: Curve3D
## The hex it stands in (the one its feet are inside), for towers to target.
## HexGrid.NO_HEX until it starts walking.
var cell := HexGrid.NO_HEX
## How far along the route this enemy has walked, in world units.
var distance := 0.0

## World units per cell, to turn `speed` into world units per second.
var _cell_length := 1.0
## The map's grid, to find `cell`. The route and this enemy are in map space.
var _grid: HexGrid
var _done := false


func _ready() -> void:
	health = max_health
	add_to_group(GROUP)


func is_alive() -> bool:
	return not _done


## How far it still has to walk to the camp, in world units. Towers shoot the
## enemy with the least left, the one closest to getting through.
func remaining_distance() -> float:
	return route.get_baked_length() - distance if route != null else INF


## The point projectiles fly at, in global space.
func aim_point() -> Vector3:
	return global_transform * (Vector3.UP * aim_height)


## Where its feet will be after `seconds` more walking, in global space, if
## nothing slows it down. Lobbed shots aim there.
func position_after(seconds: float) -> Vector3:
	if route == null:
		return global_position
	var ahead := minf(distance + speed * _cell_length * seconds, route.get_baked_length())
	return get_parent().global_transform * route.sample_baked(ahead)


## Puts the enemy at the start of `route`. `cell_length` is the distance
## between two neighbouring cell centres. `grid` is the map's, to tell which
## cell it is in; the enemy's parent must be in map space, like the route.
func start(p_route: Curve3D, cell_length: float, grid: HexGrid) -> void:
	route = p_route
	_cell_length = cell_length
	_grid = grid
	distance = 0.0
	_move()


func _process(delta: float) -> void:
	if route == null or _done:
		return
	distance += speed * _cell_length * delta
	if distance >= route.get_baked_length():
		_done = true
		remove_from_group(GROUP)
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
		remove_from_group(GROUP)
		died.emit(self)
		queue_free()


func _move() -> void:
	var here := route.sample_baked(distance)
	var ahead := route.sample_baked(minf(distance + 0.1, route.get_baked_length()))
	position = here
	if _grid != null:
		cell = _grid.hex_at(here)
	# Face the way it walks, staying upright on steps.
	var facing := Vector3(ahead.x - here.x, 0.0, ahead.z - here.z)
	if facing.length_squared() > 0.000001:
		basis = Basis.looking_at(facing)
