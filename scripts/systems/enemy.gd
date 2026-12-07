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
## Seconds between a burning enemy setting the others on its cell alight.
const SPREAD_INTERVAL := 0.5

## Cells no enemy may step into (barricades), cell → what blocks it. An enemy
## whose next step would enter one stays where it is (see waiting_at). Whatever
## blocks a cell adds itself here and removes itself when it goes.
static var blocked_cells: Dictionary[Vector2i, Object] = {}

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

@export_group("Defences")
## The damage type it takes Damage.WEAK_FACTOR × from.
@export var weakness: Damage.Type = Damage.Type.NONE
## The damage type it takes Damage.RESIST_FACTOR × from.
@export var resistance: Damage.Type = Damage.Type.NONE
## Taken off every hit (not off burning or other damage over time), but a hit
## never drops below Damage.ARMOUR_FLOOR of itself: punishes many small hits,
## barely touches big ones.
@export var armour: float = 0.0
@export_group("")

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
## The blocked cell it is waiting to step into, or HexGrid.NO_HEX.
var waiting_at := HexGrid.NO_HEX
## Damage taken while climbing a ladder is multiplied by this (rewards raise it).
var climbing_damage_factor := 1.0
## Burning (see ignite()): damage per second, seconds left, whether it spreads
## to enemies on the same cell, and seconds to the next spread.
var _burn_dps := 0.0
var _burn_left := 0.0
var _burn_spreads := false
var _spread_in := 0.0
var _flame: MeshInstance3D
var _mark_left := 0.0
var _exposed_factor := 1.0
var _exposed_left := 0.0
var _mark: MeshInstance3D
## How far along the route this enemy has walked, in world units.
var distance := 0.0

## World units per cell, to turn `speed` into world units per second.
var _cell_length := 1.0
## The map's grid, to find `cell`. The route and this enemy are in map space.
var _grid: HexGrid
## Ladder stretches of the route, as (from, to) distances along it.
var _climbs := PackedVector2Array()
## Stretches of its route on bridge decks (see RoadNetwork.Route.decks).
var _decks := PackedVector2Array()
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
		climbs: PackedVector2Array = PackedVector2Array(),
		decks: PackedVector2Array = PackedVector2Array()) -> void:
	route = p_route
	_cell_length = cell_length
	_grid = grid
	_climbs = climbs
	_decks = decks
	distance = 0.0
	_move()


func _process(delta: float) -> void:
	if _done:
		return
	if _burn_left > 0.0:
		_burn(delta)
		if _done:
			return
	if _mark_left > 0.0:
		_mark_left -= delta
		if _mark_left <= 0.0:
			_show_mark(false)
	if _exposed_left > 0.0:
		_exposed_left -= delta
		if _exposed_left <= 0.0:
			_exposed_factor = 1.0
	if route == null:
		return
	_slow_left = maxf(_slow_left - delta, 0.0)
	var before := distance
	distance += speed * _speed_factor() * _cell_length * delta
	waiting_at = HexGrid.NO_HEX
	if not blocked_cells.is_empty() and _grid != null:
		# Not into a blocked cell (unless already in it): wait where it was.
		var next_cell := _grid.hex_at(route.sample_baked(minf(distance, route.get_baked_length())))
		if next_cell != cell and blocked_cells.has(next_cell) \
				and _blocks(blocked_cells[next_cell], distance):
			distance = before
			waiting_at = next_cell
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


## Sets it on fire: `dps` damage per second for `seconds`. A stronger fire
## replaces a weaker one; the time is topped up. If `spreads`, every half
## second it sets the other enemies on its cell alight too, with what's left of
## its fire.
func ignite(dps: float, seconds: float, spreads: bool = false) -> void:
	if _done:
		return
	if _burn_left <= 0.0 or dps > _burn_dps:
		_burn_dps = dps
	_burn_left = maxf(_burn_left, seconds)
	_burn_spreads = _burn_spreads or spreads
	_show_flame(true)


func is_burning() -> bool:
	return _burn_left > 0.0


func _burn(delta: float) -> void:
	_burn_left -= delta
	if _burn_spreads:
		_spread_in -= delta
		if _spread_in <= 0.0:
			_spread_in = SPREAD_INTERVAL
			for node in get_tree().get_nodes_in_group(GROUP):
				var other := node as Enemy
				if other != null and other != self and other.cell == cell and not other.is_burning():
					other.ignite(_burn_dps, _burn_left, true)
	if _burn_left <= 0.0:
		_burn_spreads = false
		_show_flame(false)
	take_damage(_burn_dps * delta, Damage.Type.FIRE, false)


## Makes it take `factor` times the damage from everything for `seconds`
## (swamp gas). A stronger exposure replaces a weaker one; the same one tops
## up the time.
func expose(factor: float, seconds: float) -> void:
	if _done or factor <= 1.0:
		return
	if factor > _exposed_factor or _exposed_left <= 0.0:
		_exposed_factor = factor
		_exposed_left = seconds
	elif is_equal_approx(factor, _exposed_factor):
		_exposed_left = maxf(_exposed_left, seconds)


## The factor it takes damage by from exposure right now (1 = none).
func exposure() -> float:
	return _exposed_factor if _exposed_left > 0.0 else 1.0


## Marks it for `seconds` (a sniper's mark): towers with a mod that cares
## (see MarkedTargetMod) shoot it first and harder. Marking a marked enemy
## tops the time up.
func mark(seconds: float) -> void:
	if _done:
		return
	_mark_left = maxf(_mark_left, seconds)
	_show_mark(true)


func is_marked() -> bool:
	return _mark_left > 0.0


## A red point over its head while it is marked (placeholder look).
func _show_mark(on: bool) -> void:
	if on and _mark == null:
		_mark = MeshInstance3D.new()
		_mark.name = "Mark"
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.09
		mesh.bottom_radius = 0.0
		mesh.height = 0.18
		mesh.radial_segments = 8
		mesh.rings = 1
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.12, 0.1)
		mesh.material = material
		_mark.mesh = mesh
		_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Above the flame, so both show.
		_mark.position = Vector3(0.0, 1.1, 0.0)
		add_child(_mark)
	if _mark != null:
		_mark.visible = on


## A small flame over its head while it burns (placeholder look).
func _show_flame(on: bool) -> void:
	if on and _flame == null:
		_flame = MeshInstance3D.new()
		_flame.name = "Flame"
		var mesh := SphereMesh.new()
		mesh.radius = 0.1
		mesh.height = 0.2
		mesh.radial_segments = 8
		mesh.rings = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.5, 0.1)
		mesh.material = material
		_flame.mesh = mesh
		_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame.position = Vector3(0.0, 0.85, 0.0)
		add_child(_flame)
	if _flame != null:
		_flame.visible = on


## Drags it back `cells` cells along its route, towards where it came from
## (not past its start).
func pull_back(cells: float) -> void:
	if route == null or _done:
		return
	distance = maxf(distance - cells * _cell_length, 0.0)
	_move()


## The cell it will be in `cells` cells further along its route (its own cell
## without a route; the last cell past the route's end).
func cell_ahead(cells: float) -> Vector2i:
	if route == null or _grid == null:
		return cell
	var ahead := minf(distance + cells * _cell_length, route.get_baked_length())
	return _grid.hex_at(route.sample_baked(ahead))


## Whether it is on a ladder right now.
## Whether it is on a bridge deck (not on the ground). Ground effects (mud,
## spikes, burning ground) leave enemies on a deck above them alone.
func on_deck() -> bool:
	return _deck_at(distance)


func _deck_at(at: float) -> bool:
	for deck in _decks:
		if at >= deck.x and at < deck.y:
			return true
	return false


## Whether `blocker` (in blocked_cells) stops it at `at` along its route: one
## with a `deck` flag only blocks its own layer.
func _blocks(blocker: Object, at: float) -> bool:
	var on_deck: Variant = blocker.get("deck") if is_instance_valid(blocker) else null
	return on_deck == null or bool(on_deck) == _deck_at(at)


func is_climbing() -> bool:
	for climb in _climbs:
		if distance >= climb.x and distance < climb.y:
			return true
	return false


## climb_speed on a ladder, else 1; times any slow.
func _speed_factor() -> float:
	var factor := _slow_factor if _slow_left > 0.0 else 1.0
	return climb_speed * factor if is_climbing() else factor


## Takes `amount` of `type` damage, changed by its weakness and resistance,
## climbing and exposure, and its armour if it is a `hit` (a single blow, not
## damage over time).
func take_damage(amount: float, type: Damage.Type = Damage.Type.NONE, hit: bool = true) -> void:
	if _done:
		return
	amount *= Damage.factor(type, weakness, resistance)
	if is_climbing():
		amount *= climbing_damage_factor
	amount *= _exposed_factor
	if hit and armour > 0.0:
		amount = maxf(amount - armour, amount * Damage.ARMOUR_FLOOR)
	health -= amount
	if health <= 0.0:
		_die()


## Kills it outright, whatever its health and defences (dragged under).
func kill() -> void:
	if not _done:
		health = 0.0
		_die()


func _die() -> void:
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
