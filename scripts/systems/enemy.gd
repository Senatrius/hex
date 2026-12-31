class_name Enemy
extends Node3D

signal reached_camp(enemy: Enemy)
signal died(enemy: Enemy)
signal raided(enemy: Enemy)
signal cargo_dropped(enemy: Enemy)
signal hurt(enemy: Enemy, amount: float, type: Damage.Type)
signal caught_fire(enemy: Enemy)

const BURST_SCENE: PackedScene = preload("res://scenes/impact.tscn")
const SPREAD_INTERVAL := 0.5
const MOMENTUM_TURN := 0.94
const SLIDE_SPEED := 6.0
const KNOCK_REST := 1.5
const FOOTING_SECONDS := 8.0
const FOOTING_LOSS := 0.25

static var veiled: Dictionary[Vector2i, bool] = {}
static var fire_shows := false
static var rain: Liquid
static var rain_quench := 1.0
static var _alive: Array[Enemy] = []
static var _bubble_carriers: Array[Enemy] = []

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

@export_group("Model")
## How big it's drawn at each zoom.
@export var zoom_scale: ZoomScale = preload("res://resources/zoom_scales/enemy.tres")
## Where projectiles aim, above the enemy's feet (when there's no aim_marker).
@export var aim_height: float = 0.35
## The top of its head: status icons (burning, marked) float above this.
@export var head_height: float = 0.7
## Radius of the shield bubble, if it has a shield.
@export var shield_radius: float = 0.42

var level := 0

@export_group("Defences")
## The damage type it takes Damage.WEAK_FACTOR × from.
@export var weakness: Damage.Type = Damage.Type.NONE
## The damage type it takes Damage.RESIST_FACTOR × from.
@export var resistance: Damage.Type = Damage.Type.NONE
## Taken off every hit, flamethrower puffs included, but a hit never drops
## below Damage.ARMOUR_FLOOR of itself: weak hits do next to nothing however
## fast they come, big ones barely notice. Burning and other damage over time
## gets past it.
@export var armour: float = 0.0
## Damage a shield soaks up before its health (0 = no shield). It comes back
## at shield_regen per second once it hasn't been hurt for shield_delay
## seconds: many quick hits keep it down, a few big ones break it.
@export var shield: float = 0.0
@export var shield_regen: float = 6.0
@export var shield_delay: float = 2.0

@export_subgroup("Bubble")
## Damage a bubble soaks up for this enemy and every other one inside it,
## before their own shields and health (0 = no bubble). Enough damage breaks
## it; lightning overloads it: it bursts at once and hurts everyone it covered
## (see overload_bubble()).
@export var bubble: float = 0.0
@export var bubble_radius_cells: float = 1.2
## Seconds until a broken bubble is back at full strength. An overloaded one
## never comes back.
@export var bubble_rebuild: float = 6.0
## An overloaded bubble's burst, as a share of the strength it had left.
@export_range(0.0, 2.0, 0.05) var bubble_burst_share: float = 0.5
@export_subgroup("")

@export_group("Kind")
## Flies along the road: ladders don't slow it, and
## ground-only things (sprays, rollers, spikes, burning ground) can't touch it (see
## Tower.hits_fliers). Off while a net keeps it on the ground (see
## bring_down()).
@export var flying: bool = false
## How far its model sinks when it is brought down.
@export var flying_height: float = 0.0
## Speed it gains for every cell it runs straight on, as a share of its own (0
## = none). Turns, ladders and being stopped take it all away again.
@export_range(0.0, 1.0, 0.01) var momentum_per_cell: float = 0.0
## The most momentum adds, as a share of its speed.
@export_range(0.0, 5.0, 0.05) var momentum_max: float = 1.0
## Heals every other enemy within heal_radius_cells by this much per second,
## in a pulse every heal_interval seconds (0 = no healing). Healers don't heal
## each other, and of several healers only the strongest counts.
@export var heal_per_second: float = 0.0
@export var heal_radius_cells: float = 1.5
@export var heal_interval: float = 1.0
## Released where it dies (not when dragged under or at the camp): this many
## of this scene, walking on from there.
@export var cargo_scene: PackedScene
@export var cargo_count: int = 0
## Cuts any net thrown over it: neither it nor anyone else in it is caught.
@export var cuts_nets: bool = false
## How fast liquids build up on it, as a share of normal: big things take more
## glue or frost to stop (see Coating).
@export_range(0.05, 2.0, 0.05) var coat_factor: float = 1.0
## Too big for what kills ordinary enemies outright.
@export var boss: bool = false
## Towers that can reach it aim at it before anything else, whatever their
## targeting order. What hits several enemies at once still hits the others.
@export var draws_fire: bool = false
@export_group("")

var health: float
var route: Curve3D
var garrison := false
var killed_by := Damage.Type.NONE
var size_factor := 1.0
var cell := HexGrid.NO_HEX
var raid_site := -1
var raid_distance := INF
var climbing_damage_factor := 1.0
var _burn_dps := 0.0
var _burn_left := 0.0
var _burn_spreads := false
var _burn_source: TowerTally
var _spread_in := 0.0
var _signs: Array[MeshInstance3D] = []
var _flame: MeshInstance3D
var _mark_left := 0.0
var _charge_left := 0.0
var _charge_sign: MeshInstance3D
var _exposed_factor := 1.0
var _shield := 0.0
var _since_hurt := 0.0
var _shield_bubble: MeshInstance3D
var _bubble := 0.0
var _bubble_back := 0.0
var _bubble_mesh: MeshInstance3D
var _straight_cells := 0.0
var _run_heading := Vector3.ZERO
var _trail: MeshInstance3D
var _heal_wait := 0.0
var _healing := 0.0
var _healing_left := 0.0
var _heal_ring: MeshInstance3D
var _heal_flash := 0.0
var _exposed_left := 0.0
var _mark: MeshInstance3D
var distance := 0.0

var _cell_length := 1.0
var _grid: HexGrid
var _climbs := PackedVector2Array()
var _decks := PackedVector2Array()
var _wading_left := 0.0
var _slow_factor := 1.0
var _slow_left := 0.0
var _held_left := 0.0
var _footing := 0.0
var _slide_left := 0.0
var _knock_rest := 0.0
var coating: Coating
var _grounded_left := 0.0
var _sunk := 0.0
var _parts: Dictionary[Node3D, float] = {}
var _done := false


func _ready() -> void:
	health = max_health
	_shield = shield
	_heal_wait = heal_interval
	_alive.append(self)
	if flying:
		for child in get_children():
			var part := child as Node3D
			if part != null:
				_parts[part] = part.position.y
	_show_shield()
	if bubble > 0.0:
		_bubble = bubble
		_bubble_carriers.append(self)
		_show_bubble()


func _exit_tree() -> void:
	_alive.erase(self)
	_bubble_carriers.erase(self)


static func all() -> Array[Enemy]:
	return _alive.duplicate()


static func on_hexes(hexes: Dictionary[Vector2i, bool]) -> Array[Enemy]:
	return _alive.filter(func(enemy: Enemy) -> bool: return hexes.has(enemy.cell))


static func near(point: Vector3, radius: float) -> Array[Enemy]:
	var centre := Vector2(point.x, point.z)
	return _alive.filter(func(enemy: Enemy) -> bool:
		return centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) <= radius)


func level_factor(source: TowerTally) -> float:
	return Damage.level_factor(source.level, level) if source != null else 1.0


func toughen(factor: float) -> void:
	max_health *= factor
	shield *= factor
	bubble *= factor
	heal_per_second *= factor


func shield_left() -> float:
	return _shield


func bubble_left() -> float:
	return _bubble


func bubble_covers(enemy: Enemy) -> bool:
	return _bubble > 0.0 and is_alive() \
			and global_position.distance_to(enemy.global_position) <= _bubble_reach()


func overload_bubble() -> void:
	if _bubble <= 0.0:
		return
	var covered := _alive.filter(bubble_covers)
	var burst := _bubble * bubble_burst_share
	_bubble = 0.0
	_bubble_back = INF
	_show_bubble()
	_show_burst()
	for enemy in covered:
		enemy.take_damage(burst, Damage.Type.SHOCK, false)


func _bubble_reach() -> float:
	return bubble_radius_cells * _cell_length


func heal(amount: float) -> void:
	if not _done:
		health = minf(health + amount, max_health)


func receive_healing(per_second: float, seconds: float) -> void:
	var already := _healing if _healing_left > 0.0 else 0.0
	if per_second <= already:
		return
	heal((per_second - already) * seconds)
	_healing = per_second
	_healing_left = seconds * 0.9


func is_alive() -> bool:
	return not _done


func remaining_distance() -> float:
	return route.get_baked_length() - distance if route != null else INF


func aim_point() -> Vector3:
	return global_transform * (Vector3.UP * (aim_height - _sunk))


func position_after(seconds: float) -> Vector3:
	if route == null:
		return global_position
	var held := _held_left
	var pace := _slow_factor if _slow_left > 0.0 else 1.0
	if coating != null:
		held = maxf(held, coating.stop_left())
		pace = minf(pace, coating.walking_factor())
	pace *= climb_speed if is_climbing() else 1.0
	var ahead := distance + speed * pace * (1.0 + momentum()) * _cell_length * maxf(seconds - held, 0.0)
	return get_parent().global_transform * route.sample_baked(minf(ahead, route.get_baked_length()))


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


func follow(leader: Enemy, behind_cells: float) -> void:
	start(leader.route, leader._cell_length, leader._grid, leader._climbs, leader._decks)
	distance = maxf(leader.distance - behind_cells * _cell_length, 0.0)
	_move()


func _physics_process(delta: float) -> void:
	if _done:
		return
	if _burn_left > 0.0:
		_burn(delta)
		if _done:
			return
	if _charge_left > 0.0:
		_charge_left -= delta
		if _charge_left <= 0.0:
			_charge_sign.visible = false
	if _mark_left > 0.0:
		_mark_left -= delta
		if _mark_left <= 0.0:
			_show_mark(false)
	if _exposed_left > 0.0:
		_exposed_left -= delta
		if _exposed_left <= 0.0:
			_exposed_factor = 1.0
	if shield > 0.0:
		_since_hurt += delta
		if _since_hurt >= shield_delay and _shield < shield:
			_shield = minf(_shield + shield_regen * delta, shield)
			_show_shield()
	_healing_left = maxf(_healing_left - delta, 0.0)
	if heal_per_second > 0.0:
		_heal_nearby(delta)
	if bubble > 0.0 and _bubble <= 0.0:
		_bubble_back -= delta
		if _bubble_back <= 0.0:
			_bubble = bubble
			_show_bubble()
	if route == null:
		return
	_slow_left = maxf(_slow_left - delta, 0.0)
	_wading_left = maxf(_wading_left - delta, 0.0)
	if _held_left <= 0.0 and (coating == null or not coating.is_stopping()):
		_footing = maxf(_footing - FOOTING_LOSS * delta, 0.0)
	_held_left = maxf(_held_left - delta, 0.0)
	_knock_rest = maxf(_knock_rest - delta, 0.0)
	if coating != null:
		coating.tick(delta)
		if coating.corrosion() > 0.0:
			take_damage(coating.corrosion() * delta, Damage.Type.NONE, false, coating.spray.source)
			if _done:
				return
	if not _parts.is_empty():
		_hover(delta)
	var before := distance
	if _slide_left > 0.0:
		var slid := minf(SLIDE_SPEED * _cell_length * delta, _slide_left)
		_slide_left -= slid
		distance = maxf(distance - slid, 0.0)
	else:
		distance += speed * _speed_factor() * (1.0 + momentum()) * _cell_length * delta
	if raid_site >= 0 and distance >= raid_distance:
		raided.emit(self)
		raid_site = -1
	if distance >= route.get_baked_length():
		_done = true
		_alive.erase(self)
		reached_camp.emit(self)
		queue_free()
		return
	_move()
	if momentum_per_cell > 0.0:
		_gather_momentum(distance - before)


func slow(factor: float, seconds: float) -> void:
	if factor <= 0.0:
		if seconds > _held_left:
			_held_left += _give_way(seconds - _held_left)
	elif _slow_left <= 0.0 or factor < _slow_factor:
		_slow_factor = factor
		_slow_left = seconds
	elif is_equal_approx(factor, _slow_factor):
		_slow_left = maxf(_slow_left, seconds)


func bring_down(seconds: float) -> bool:
	if _done or (not flying and _grounded_left <= 0.0):
		return false
	var fell := flying
	flying = false
	_grounded_left = maxf(_grounded_left, seconds)
	return fell


func _hover(delta: float) -> void:
	if _grounded_left > 0.0:
		_grounded_left -= delta
		if _grounded_left <= 0.0:
			flying = true
	var wanted := 0.0 if flying else flying_height
	if _sunk == wanted:
		return
	_sunk = move_toward(_sunk, wanted, flying_height * delta * (1.5 if flying else 5.0))
	for part in _parts:
		part.position.y = _parts[part] - _sunk


func wade(factor: float, seconds: float) -> void:
	if flying:
		return
	_wading_left = seconds
	slow(factor, seconds)


func is_over_water() -> bool:
	return not flying and (_wading_left > 0.0 or on_deck())


func is_slowed() -> bool:
	return is_held() or _slow_left > 0.0 or (coating != null and coating.speed_factor() < 1.0)


func is_held() -> bool:
	return _held_left > 0.0


func coat(spray: Spray, share: float) -> bool:
	if _done:
		return false
	if coating == null:
		var meshes: Array[GeometryInstance3D] = []
		for node in find_children("*", "MeshInstance3D", true, false):
			if not node in _signs:
				meshes.append(node)
		coating = Coating.new(self, meshes)
	var covered := coating.add(spray, share * (1.0 if spray.liquid.ignores_size else coat_factor))
	if covered and coating.is_stopping():
		coating.shorten_stop(_give_way(coating.stop_left()))
	return covered


func lightning_leap() -> float:
	return maxf(coating.lightning_leap() if coating != null else 0.0,
			rain.lightning_leap if rain != null else 0.0)


func conducts() -> bool:
	return (rain != null and rain.conducts) or (coating != null and coating.conducts())


func ignite(dps: float, seconds: float, spreads: bool = false, source: TowerTally = null) -> void:
	if _done:
		return
	if _burn_left <= 0.0 or dps > _burn_dps:
		_burn_dps = dps
		_burn_source = source
	var caught := _burn_left <= 0.0
	_burn_left = maxf(_burn_left, seconds)
	_burn_spreads = _burn_spreads or spreads
	_show_flame(true)
	if caught:
		caught_fire.emit(self)


func is_burning() -> bool:
	return _burn_left > 0.0


func _burn(delta: float) -> void:
	_burn_left -= delta * rain_quench
	if _burn_spreads:
		_spread_in -= delta
		if _spread_in <= 0.0:
			_spread_in = SPREAD_INTERVAL
			for other in all():
				if other != self and other.cell == cell and not other.is_burning():
					other.ignite(_burn_dps, _burn_left, true, _burn_source)
	if _burn_left <= 0.0:
		_burn_spreads = false
		_show_flame(false)
	take_damage(_burn_dps * delta, Damage.Type.FIRE, false, _burn_source, false)


func expose(factor: float, seconds: float) -> void:
	if _done or factor <= 1.0:
		return
	if factor > _exposed_factor or _exposed_left <= 0.0:
		_exposed_factor = factor
		_exposed_left = seconds
	elif is_equal_approx(factor, _exposed_factor):
		_exposed_left = maxf(_exposed_left, seconds)


func exposure() -> float:
	return _exposed_factor if _exposed_left > 0.0 else 1.0


func mark(seconds: float) -> void:
	if _done:
		return
	_mark_left = maxf(_mark_left, seconds)
	_show_mark(true)


func _add_sign(mesh: PrimitiveMesh, color: Color, height: float) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.position.y = height
	add_child(made)
	_signs.append(made)
	return made


static func _ball(radius: float, segments: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	@warning_ignore("integer_division")
	mesh.rings = segments / 2
	return mesh


static func _cone(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return mesh


static func _ring(inner: float, outer: float, rings: int) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = rings
	mesh.ring_segments = 4
	return mesh


func _show_mark(on: bool) -> void:
	if on and _mark == null:
		_mark = _add_sign(_cone(0.09, 0.0, 0.18), Color(1.0, 0.12, 0.1), head_height + 0.4)
	if _mark != null:
		_mark.visible = on


func _show_flame(on: bool) -> void:
	if on and _flame == null:
		_flame = _add_sign(_ball(0.1, 8), Color(1.0, 0.5, 0.1), head_height + 0.15)
	if _flame != null:
		_flame.visible = on


func charge(seconds: float) -> void:
	if _done:
		return
	_charge_left = maxf(_charge_left, seconds)
	if _charge_sign == null:
		_charge_sign = _add_sign(_ring(0.10, 0.14, 10), Color(0.55, 0.85, 1.0), head_height + 0.12)
	_charge_sign.visible = true


func _show_heal_ring() -> void:
	if _heal_ring == null:
		_heal_ring = _add_sign(_ring(0.92, 1.0, 24), Color(0.4, 1.0, 0.45, 0.6), 0.05)
	_size_heal_ring()
	_heal_ring.visible = true
	_heal_flash = 0.3


func _show_shield() -> void:
	if shield <= 0.0:
		return
	if _shield_bubble == null:
		_shield_bubble = _add_sign(_ball(shield_radius, 16), Color(0.4, 0.7, 1.0, 0.35), aim_height)
	var share := _shield / shield
	_shield_bubble.visible = share > 0.01
	_fade(_shield_bubble, 0.1 + 0.3 * share)


func _show_bubble() -> void:
	if _bubble_mesh == null:
		_bubble_mesh = _add_sign(_ball(1.0, 24), Color(0.75, 0.45, 1.0, 0.3), 0.0)
		_size_bubble()
	_bubble_mesh.visible = _bubble > 0.0
	_fade(_bubble_mesh, 0.1 + 0.2 * _bubble / bubble)


func _show_trail() -> void:
	if _trail == null:
		_trail = _add_sign(_cone(0.0, 0.16, 1.0), Color(1.0, 0.45, 0.1, 0.7), 0.0)
	var length := momentum() * 1.5
	_trail.visible = length > 0.1
	_trail.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(
			Vector3(1.0, maxf(length, 0.01), 1.0)), Vector3(0.0, aim_height, 0.1 + length * 0.5))


static func _fade(made: MeshInstance3D, alpha: float) -> void:
	((made.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color.a = alpha


func _give_way(seconds: float) -> float:
	var given := seconds * maxf(1.0 - _footing / FOOTING_SECONDS, 0.0)
	_footing += given
	return given


func _cells_given(cells: float) -> float:
	var pace := maxf(speed, 0.01)
	return _give_way(cells / pace) * pace


func pull_back(cells: float) -> void:
	if route == null or _done:
		return
	distance = maxf(distance - _cells_given(cells) * _cell_length, 0.0)
	_lose_momentum()
	_move()


func way_left() -> float:
	return route.get_baked_length() - distance if route != null else 0.0


func slide_back(cells: float) -> void:
	if route == null or _done:
		return
	var more := cells - _slide_left / _cell_length
	if more > 0.0:
		_slide_left += _cells_given(more) * _cell_length
	_lose_momentum()


func knock_back(cells: float) -> void:
	if boss or _knock_rest > 0.0:
		return
	_knock_rest = KNOCK_REST
	slide_back(cells)


func on_deck() -> bool:
	return _deck_at(distance)


func _deck_at(at: float) -> bool:
	for deck in _decks:
		if at >= deck.x and at < deck.y:
			return true
	return false


func is_climbing() -> bool:
	if flying:
		return false
	for climb in _climbs:
		if distance >= climb.x and distance < climb.y:
			return true
	return false


func momentum() -> float:
	return minf(_straight_cells * momentum_per_cell, momentum_max)


func _gather_momentum(walked: float) -> void:
	var ahead := route.sample_baked(minf(distance + 0.1, route.get_baked_length())) - position
	ahead.y = 0.0
	ahead = ahead.normalized()
	if walked <= 0.0 or is_climbing() or ahead.dot(_run_heading) < MOMENTUM_TURN:
		_lose_momentum()
		_run_heading = ahead
	else:
		_straight_cells += walked / _cell_length
	_show_trail()


func _lose_momentum() -> void:
	_straight_cells = 0.0


func _speed_factor() -> float:
	if _held_left > 0.0:
		return 0.0
	var factor := _slow_factor if _slow_left > 0.0 else 1.0
	if coating != null:
		factor = minf(factor, coating.speed_factor())
	return climb_speed * factor if is_climbing() else factor


func is_hidden() -> bool:
	return veiled.has(cell) and not (fire_shows and is_burning())


func take_damage(amount: float, type: Damage.Type = Damage.Type.NONE, hit: bool = true,
		source: TowerTally = null, by_level: bool = true) -> void:
	if _done:
		return
	amount *= Damage.factor(type, weakness, resistance) * (level_factor(source) if by_level else 1.0)
	if coating != null:
		amount *= coating.damage_factor(type)
		if type == Damage.Type.FIRE and coating.burns() and not is_burning():
			ignite(coating.spray.burn_dps * level_factor(coating.spray.source),
					coating.liquid.burn_seconds, true, coating.spray.source)
			if _done:
				return
	if is_climbing():
		amount *= climbing_damage_factor
	amount *= _exposed_factor
	if hit and armour > 0.0:
		var plate := armour * (coating.armour_factor() if coating != null else 1.0)
		amount = maxf(amount - plate, amount * Damage.ARMOUR_FLOOR)
	if not _bubble_carriers.is_empty():
		amount = _through_bubbles(amount, type)
		if _done or amount <= 0.0:
			return
	var real := minf(amount, health + _shield)
	if source != null:
		source.record(real)
	hurt.emit(self, real, type)
	if _done:
		return
	if shield > 0.0:
		_since_hurt = 0.0
		var soaked := minf(_shield, amount)
		_shield -= soaked
		amount -= soaked
		_show_shield()
	health -= amount
	if health <= 0.0:
		killed_by = type
		if source != null:
			source.kills += 1
		_die()


func _through_bubbles(amount: float, type: Damage.Type) -> float:
	for carrier in _bubble_carriers.duplicate():
		if not is_instance_valid(carrier) or not carrier.bubble_covers(self):
			continue
		if type == Damage.Type.SHOCK:
			carrier.overload_bubble()
			if _done:
				return 0.0
			continue
		amount = carrier._soak(amount)
		if amount <= 0.0:
			return 0.0
	return amount


func _soak(amount: float) -> float:
	var soaked := minf(_bubble, amount)
	_bubble -= soaked
	if _bubble <= 0.0:
		_bubble_back = bubble_rebuild
	_show_bubble()
	return amount - soaked


func kill(source: TowerTally = null) -> void:
	if not _done:
		if source != null:
			source.record(health)
			source.kills += 1
		health = 0.0
		_die(false)


func is_charged() -> bool:
	return _charge_left > 0.0


func turn_back() -> void:
	if _done:
		return
	_done = true
	_alive.erase(self)
	set_physics_process(false)
	queue_free()


func _die(release_cargo: bool = true) -> void:
	_done = true
	_alive.erase(self)
	died.emit(self)
	if release_cargo and cargo_scene != null and cargo_count > 0:
		cargo_dropped.emit(self)
	queue_free()


func swallow(centre: Vector3, seconds: float) -> void:
	if _done:
		return
	_done = true
	_alive.erase(self)
	died.emit(self)
	set_physics_process(false)
	var from := global_position - centre
	var size := scale
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(t: float) -> void:
		global_position = centre + from.rotated(Vector3.UP, t * TAU * 1.25) * (1.0 - t) \
				+ Vector3.DOWN * t * t * 0.3 * _cell_length
		rotate_y(0.2)
		scale = size * (1.0 - 0.6 * t), 0.0, 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(queue_free)


func _heal_nearby(delta: float) -> void:
	if _heal_flash > 0.0:
		_heal_flash -= delta
		if _heal_ring != null:
			_heal_ring.visible = _heal_flash > 0.0
	_heal_wait -= delta
	if _heal_wait > 0.0:
		return
	_heal_wait = heal_interval
	for other in near(global_position, heal_radius_cells * _cell_length):
		if other.heal_per_second <= 0.0:
			other.receive_healing(heal_per_second, heal_interval)
	_show_heal_ring()


func _size_heal_ring() -> void:
	_heal_ring.scale = Vector3.ONE * heal_radius_cells * _cell_length / maxf(scale.x, 0.001)


func _size_bubble() -> void:
	_bubble_mesh.scale = Vector3.ONE * _bubble_reach() / maxf(scale.x, 0.001)


func _show_burst() -> void:
	var burst := BURST_SCENE.instantiate() as Impact
	burst.radius = _bubble_reach()
	get_parent().add_child(burst)
	burst.global_position = global_position


func _move() -> void:
	var here := route.sample_baked(distance)
	var ahead := route.sample_baked(minf(distance + 0.1, route.get_baked_length()))
	position = here
	if _grid != null:
		cell = _grid.world_to_axial(here)
	var facing := Vector3(ahead.x - here.x, 0.0, ahead.z - here.z)
	var turned := basis.orthonormalized()
	if facing.length_squared() > 0.000001:
		turned = Basis.looking_at(facing)
	var size := size_factor * (zoom_scale.factor() if zoom_scale != null else 1.0)
	basis = turned.scaled(Vector3.ONE * size)
	if _bubble_mesh != null and _bubble_mesh.visible:
		_size_bubble()
	if _heal_ring != null and _heal_ring.visible:
		_size_heal_ring()
