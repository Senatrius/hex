class_name Enemy
extends Node3D
## Walks a route from a spawn point to the camp. The route is a Curve3D in the
## parent node's space (see RoadNetwork.route_from()). On ladders it climbs at
## climb_speed. Its look lives in
## enemy.tscn, so the art can change without touching this script.

signal reached_camp(enemy: Enemy)
signal died(enemy: Enemy)
## A raider got to the settlement it raids (see raid_site).
signal raided(enemy: Enemy)

## Every living enemy is in this group, so towers can find them.
const GROUP := &"enemies"

@export var max_health: float = 10.0
## Movement speed, in cells per second.
@export var speed: float = 1.0
## Speed on ladders up and down cliffs, as a part of `speed`. Slow climbers
## stay longer in the cells around a ladder. 1 for enemies that don't climb,
## such as fliers.
@export_range(0.05, 1.0, 0.01) var climb_speed: float = 0.3
## Health the camp loses when this enemy reaches it.
@export var camp_damage: int = 1
## Gold the player earns for killing it.
@export var bounty: int = 1
## Where projectiles aim, above the enemy's feet.
@export var aim_height: float = 0.35

var health: float
var route: Curve3D
## Part of a besieged settlement's garrison (see WaveSpawner.besiege()): it
## doesn't hurt the camp, it breaks the siege.
var garrison := false
## The hex it stands in (the one its feet are inside), for towers to target.
## HexGrid.NO_HEX until it starts walking.
var cell := HexGrid.NO_HEX
## Raiders: the settlement (site index) they raid on the way, or -1, and how
## far along the route they get there. Set before start().
var raid_site := -1
var raid_distance := INF
## Damage taken while climbing a ladder is multiplied by this (rewards raise it).
var climbing_damage_factor := 1.0
## How far along the route this enemy has walked, in world units.
var distance := 0.0

## World units per cell, to turn `speed` into world units per second.
var _cell_length := 1.0
## The map's grid, to find `cell`. The route and this enemy are in map space.
var _grid: HexGrid
## Ladder stretches of the route, as (from, to) distances along it.
var _climbs := PackedVector2Array()
## A slow from traps and the like (see slow()): its speed factor and seconds left.
var _slow_factor := 1.0
var _slow_left := 0.0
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
func start(p_route: Curve3D, cell_length: float, grid: HexGrid,
		climbs: PackedVector2Array = PackedVector2Array()) -> void:
	route = p_route
	_cell_length = cell_length
	_grid = grid
	_climbs = climbs
	distance = 0.0
	_move()


func _process(delta: float) -> void:
	if route == null or _done:
		return
	_slow_left = maxf(_slow_left - delta, 0.0)
	distance += speed * _speed_factor() * _cell_length * delta
	if raid_site >= 0 and distance >= raid_distance:
		raided.emit(self)
		raid_site = -1
	if distance >= route.get_baked_length():
		_done = true
		remove_from_group(GROUP)
		reached_camp.emit(self)
		queue_free()
		return
	_move()


## Slows it to `factor` of its speed for `seconds`. A stronger slow replaces a
## weaker one; the same slow again only tops up the time.
func slow(factor: float, seconds: float) -> void:
	if _slow_left <= 0.0 or factor < _slow_factor:
		_slow_factor = factor
		_slow_left = seconds
	elif is_equal_approx(factor, _slow_factor):
		_slow_left = maxf(_slow_left, seconds)


func is_slowed() -> bool:
	return _slow_left > 0.0


## Drags it back `cells` cells along its route, towards where it came from
## (not past its start).
func pull_back(cells: float) -> void:
	if route == null or _done:
		return
	distance = maxf(distance - cells * _cell_length, 0.0)
	_move()


## Whether it is on a ladder right now.
func is_climbing() -> bool:
	for climb in _climbs:
		if distance >= climb.x and distance < climb.y:
			return true
	return false


## climb_speed on a ladder, else 1; times any slow.
func _speed_factor() -> float:
	var factor := _slow_factor if _slow_left > 0.0 else 1.0
	return climb_speed * factor if is_climbing() else factor


func take_damage(amount: float) -> void:
	if _done:
		return
	if is_climbing():
		amount *= climbing_damage_factor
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
