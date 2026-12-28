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
## It died with cargo (see cargo_scene): whoever spawned it releases the cargo
## where it died (WaveSpawner does).
signal cargo_dropped(enemy: Enemy)
## It lost `amount` of shield and health, all modifiers counted.
signal hurt(enemy: Enemy, amount: float, type: Damage.Type)
## It caught fire (it wasn't burning before).
signal caught_fire(enemy: Enemy)

## Every living enemy is in this group, so towers can find them.
const GROUP := &"enemies"
## The flash of an overloaded bubble.
const BURST_SCENE: PackedScene = preload("res://scenes/impact.tscn")
## Seconds between a burning enemy setting the others on its cell alight.
const SPREAD_INTERVAL := 0.5
## Turning further than this from the way it started running (cosine) takes an
## enemy's momentum: well under the gentlest turn of the road, 60 degrees.
const MOMENTUM_TURN := 0.94
## Cells per second it slides when dragged or knocked back.
const SLIDE_SPEED := 6.0
## Seconds after a knock back before another can move it, so many cannons
## can't keep one in place.
const KNOCK_REST := 1.5
## Holding it in place and moving it back wear off: the more of it an enemy has
## had lately, in seconds of walking lost, the better its footing, and at this
## many nothing holds or moves it. So no tower can keep one in place forever.
const FOOTING_SECONDS := 8.0
## Seconds of footing it loses again for every second it isn't held.
const FOOTING_LOSS := 0.25

## Cells no enemy may step into (barricades), cell → what blocks it. An enemy
## whose next step would enter one stays where it is (see waiting_at). Whatever
## blocks a cell adds itself here and removes itself when it goes.
static var blocked_cells: Dictionary[Vector2i, Object] = {}
## Region rules on enemies, by hex: [speed, damage taken, flier speed, flier
## damage taken]. Filled by RegionEffects.
static var region_effects: Dictionary[Vector2i, PackedFloat32Array] = {}
## Hexes nobody can see into (see AshSmoke).
static var smoke: Dictionary[Vector2i, bool] = {}
## The water everyone is wet with while it rains, or null (see Thunderstorm),
## and how many times faster it puts out whoever burns.
static var rain: Liquid
static var rain_quench := 1.0
## Enemies on the map that have a bubble, up or not.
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
## Optional Marker3D on the model where shots aim (the chest, say). It follows
## the model's animation. None: aim_height above the feet.
@export var aim_marker: Node3D
## The top of its head: status icons (burning, marked) float above this.
@export var head_height: float = 0.7
## Radius of the shield bubble, if it has a shield.
@export var shield_radius: float = 0.42
## Optional: plays walk / climb / hack / held animations as it moves. Missing
## animations are skipped (climb falls back to walk, held to none).
@export var animation_player: AnimationPlayer
@export var walk_animation: StringName = &"walk"
@export var climb_animation: StringName = &"climb"
## While it waits at a barricade, hacking at it.
@export var hack_animation: StringName = &"hack"
## While it's held in place (pinned, militia).
@export var held_animation: StringName = &"idle"
## Walk and climb animations play at the speed it moves (slowed = slower).
@export var scale_animation_speed: bool = true
## Spawned where it dies (a puff, a corpse that sinks), beside it in the tree.
## Not when it reaches the camp.
@export var death_effect: PackedScene

## Towers below this level do less damage to it (see Damage.level_factor()).
## Rises with the waves (WaveProfile.enemy_level()).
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
## Flies along the road: ladders don't slow it, barricades don't stop it, and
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
## How hard it hacks at a barricade, as a multiple of an ordinary enemy (see
## Barricade.siege_dps).
@export var siege_damage: float = 1.0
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
## Part of a besieged settlement's garrison (see WaveSpawner.besiege()): it
## doesn't hurt the camp, it breaks the siege.
var garrison := false
## The kind of damage that killed it (NONE while it lives or when dragged
## under), for whoever listens to `died`.
var killed_by := Damage.Type.NONE
## Drawn this much bigger than its kind (garrison troops).
var size_factor := 1.0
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
## The tower that lit it, if one did.
var _burn_source: TowerTally
var _spread_in := 0.0
var _flame: MeshInstance3D
var _mark_left := 0.0
## Seconds it stays charged by lightning (see StaticMod).
var _charge_left := 0.0
var _charge_sign: MeshInstance3D
var _exposed_factor := 1.0
## Shield left, and seconds since it was last hurt.
var _shield := 0.0
var _since_hurt := 0.0
var _shield_bubble: MeshInstance3D
var _bubble := 0.0
## Seconds until the broken bubble is back (INF once overloaded).
var _bubble_back := 0.0
var _bubble_mesh: MeshInstance3D
## Cells it has run straight on, and the way it is running.
var _straight_cells := 0.0
var _run_heading := Vector3.ZERO
var _trail: MeshInstance3D
var _heal_wait := 0.0
## The healing per second it is getting from healers, and how long that lasts.
var _healing := 0.0
var _healing_left := 0.0
var _heal_ring: MeshInstance3D
var _heal_flash := 0.0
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
## Seconds it still counts as wading (see wade()).
var _wading_left := 0.0
## A slow from traps and the like (see slow()): its speed factor and seconds left.
var _slow_factor := 1.0
var _slow_left := 0.0
## Seconds it is still held in place for (see slow()), on top of any slow.
var _held_left := 0.0
## Seconds of walking lately lost to holds and pushes (see FOOTING_SECONDS).
var _footing := 0.0
## World units it still has to slide back, and seconds until it can be
## knocked back again.
var _slide_left := 0.0
var _knock_rest := 0.0
## The liquid sprayed over it (made when first sprayed; see coat()).
var coating: Coating
## Seconds until a flier brought down takes off again, how far its model has
## sunk, and the model's parts with their heights.
var _grounded_left := 0.0
var _sunk := 0.0
var _parts: Dictionary[Node3D, float] = {}
var _done := false


func _ready() -> void:
	health = max_health
	_shield = shield
	_heal_wait = heal_interval
	add_to_group(GROUP)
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
	_bubble_carriers.erase(self)


## What the tower `source` belongs to does to it, as a share of its full
## damage. Null: it isn't a tower that hurts it, so its level doesn't matter.
func level_factor(source: TowerTally) -> float:
	return Damage.level_factor(source.level, level) if source != null else 1.0


## Makes it `factor` times as tough (a later wave): health, shield, bubble
## and healing. Call before it enters the tree.
func toughen(factor: float) -> void:
	max_health *= factor
	shield *= factor
	bubble *= factor
	heal_per_second *= factor


## The shield it has left.
func shield_left() -> float:
	return _shield


## The strength its bubble has left (0 while it is down).
func bubble_left() -> float:
	return _bubble


## Whether its bubble is up and `enemy` (itself included) stands inside.
func bubble_covers(enemy: Enemy) -> bool:
	return _bubble > 0.0 and is_alive() \
			and global_position.distance_to(enemy.global_position) <= _bubble_reach()


## Lightning got to its bubble: it bursts for good, and everyone it covered,
## itself included, takes bubble_burst_share of the strength it had left. The
## burst is lightning too, so it sets off other bubbles it reaches.
func overload_bubble() -> void:
	if _bubble <= 0.0:
		return
	var covered: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and bubble_covers(enemy):
			covered.append(enemy)
	var burst := _bubble * bubble_burst_share
	_bubble = 0.0
	_bubble_back = INF
	_show_bubble()
	_show_burst()
	for enemy in covered:
		enemy.take_damage(burst, Damage.Type.SHOCK, false)


func _bubble_reach() -> float:
	return bubble_radius_cells * _cell_length


## Heals it by `amount`, up to its full health.
func heal(amount: float) -> void:
	if not _done:
		health = minf(health + amount, max_health)


## A healer's pulse, worth `per_second` for `seconds`. Healers don't add up: a
## stronger pulse only adds what the one still working lacks.
func receive_healing(per_second: float, seconds: float) -> void:
	var already := _healing if _healing_left > 0.0 else 0.0
	if per_second <= already:
		return
	heal((per_second - already) * seconds)
	_healing = per_second
	# A little short, so the same healer's next pulse always counts.
	_healing_left = seconds * 0.9


func is_alive() -> bool:
	return not _done


## How far it still has to walk to the camp, in world units. Towers shoot the
## enemy with the least left, the one closest to getting through.
func remaining_distance() -> float:
	return route.get_baked_length() - distance if route != null else INF


## The point projectiles fly at, in global space.
func aim_point() -> Vector3:
	if aim_marker != null and aim_marker.is_inside_tree():
		return aim_marker.global_position
	return global_transform * (Vector3.UP * (aim_height - _sunk))


## Where its feet will be after `seconds`, in global space, going by how it
## moves now: slows, ladders and momentum count, and it waits out a hold.
## Lobbed shots aim there.
func position_after(seconds: float) -> Vector3:
	if route == null:
		return global_position
	var held := _held_left
	var pace := _slow_factor if _slow_left > 0.0 else 1.0
	if coating != null:
		held = maxf(held, coating.stop_left())
		pace = minf(pace, coating.walking_factor())
	pace *= _region_effect(0) * (climb_speed if is_climbing() else 1.0)
	var ahead := distance + speed * pace * (1.0 + momentum()) * _cell_length * maxf(seconds - held, 0.0)
	return get_parent().global_transform * route.sample_baked(minf(ahead, route.get_baked_length()))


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


## Puts the enemy on `leader`'s road, `behind_cells` behind it (cargo spilling
## from a cart). Its parent must be the leader's.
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
	if not _parts.is_empty():
		_hover(delta)
	var before := distance
	if _slide_left > 0.0:
		var slid := minf(SLIDE_SPEED * _cell_length * delta, _slide_left)
		_slide_left -= slid
		distance = maxf(distance - slid, 0.0)
	else:
		distance += speed * _speed_factor() * (1.0 + momentum()) * _cell_length * delta
	waiting_at = HexGrid.NO_HEX
	if not blocked_cells.is_empty() and _grid != null:
		# Not into a blocked cell (unless already in it): wait where it was.
		var next_cell := _grid.world_to_axial(route.sample_baked(minf(distance, route.get_baked_length())))
		if not flying and next_cell != cell and blocked_cells.has(next_cell) \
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
	if momentum_per_cell > 0.0:
		_gather_momentum(distance - before)
	_animate()


## Slows it to `factor` of its speed for `seconds`. A stronger slow replaces a
## weaker one; the same slow again only tops up the time. A factor of 0 holds
## it in place, and a slow it has besides goes on when that is over.
func slow(factor: float, seconds: float) -> void:
	if factor <= 0.0:
		if seconds > _held_left:
			_held_left += _give_way(seconds - _held_left)
	elif _slow_left <= 0.0 or factor < _slow_factor:
		_slow_factor = factor
		_slow_left = seconds
	elif is_equal_approx(factor, _slow_factor):
		_slow_left = maxf(_slow_left, seconds)


## Brings a flier down to the ground for `seconds`: until it takes off again it
## walks like the rest, and everything on the ground can touch it. Returns
## whether it was in the air.
func bring_down(seconds: float) -> bool:
	if _done or (not flying and _grounded_left <= 0.0):
		return false
	var fell := flying
	flying = false
	_grounded_left = maxf(_grounded_left, seconds)
	return fell


## Whether it is a flier kept on the ground.
func is_brought_down() -> bool:
	return _grounded_left > 0.0


## Counts down to taking off again, and moves the model down or up.
func _hover(delta: float) -> void:
	if _grounded_left > 0.0:
		_grounded_left -= delta
		if _grounded_left <= 0.0:
			flying = true
	var wanted := 0.0 if flying else flying_height
	if _sunk == wanted:
		return
	# Falls fast, climbs slowly.
	_sunk = move_toward(_sunk, wanted, flying_height * delta * (1.5 if flying else 5.0))
	for part in _parts:
		part.position.y = _parts[part] - _sunk


## Goes through deep water for `seconds`, at `factor` of its speed.
func wade(factor: float, seconds: float) -> void:
	if flying:
		return
	_wading_left = seconds
	slow(factor, seconds)


## Whether there is water under it: on a bridge, or wading.
func is_over_water() -> bool:
	return not flying and (_wading_left > 0.0 or on_deck())


func is_slowed() -> bool:
	return is_held() or _slow_left > 0.0 or (coating != null and coating.speed_factor() < 1.0)


## Whether something holds it in place (not the liquid on it).
func is_held() -> bool:
	return _held_left > 0.0


## Puts `share` of a full cover of `spray` on it (see Coating), less for big
## enemies. Returns whether that is what covered it.
func coat(spray: Spray, share: float) -> bool:
	if _done:
		return false
	if coating == null:
		var meshes: Array[GeometryInstance3D] = []
		for node in find_children("*", "MeshInstance3D", true, false):
			if not _is_marking(node):
				meshes.append(node)
		coating = Coating.new(self, meshes)
	var covered := coating.add(spray, share * coat_factor)
	if covered and coating.is_stopping():
		# Being stuck or frozen counts as being held.
		coating.shorten_stop(_give_way(coating.stop_left()))
	return covered


## Cells further lightning can jump to it: it is wet from a spray or the rain.
func lightning_leap() -> float:
	return maxf(coating.lightning_leap() if coating != null else 0.0,
			rain.lightning_leap if rain != null else 0.0)


## Whether lightning jumping to it loses none of its strength.
func conducts() -> bool:
	return (rain != null and rain.conducts) or (coating != null and coating.conducts())


## Whether `node` is one of the signs drawn on it (bubble, flame…), not its
## model.
func _is_marking(node: Node) -> bool:
	return node in [_flame, _mark, _shield_bubble, _bubble_mesh, _trail, _heal_ring]


## Sets it on fire: `dps` damage per second for `seconds`. A stronger fire
## replaces a weaker one; the time is topped up. If `spreads`, every half
## second it sets the other enemies on its cell alight too, with what's left of
## its fire.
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
			for node in get_tree().get_nodes_in_group(GROUP):
				var other := node as Enemy
				if other != null and other != self and other.cell == cell and not other.is_burning():
					other.ignite(_burn_dps, _burn_left, true, _burn_source)
	if _burn_left <= 0.0:
		_burn_spreads = false
		_show_flame(false)
	take_damage(_burn_dps * delta, Damage.Type.FIRE, false, _burn_source, false)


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


## Marks it for `seconds` (a sniper's Spotter upgrade): a red point shows over
## its head. Marking a marked enemy tops the time up.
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
		_mark.position = Vector3(0.0, head_height + 0.4, 0.0)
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
		_flame.position = Vector3(0.0, head_height + 0.15, 0.0)
		add_child(_flame)
	if _flame != null:
		_flame.visible = on


## How much of `seconds` of lost walking it puts up with, which adds to its
## footing.
func _give_way(seconds: float) -> float:
	var given := seconds * maxf(1.0 - _footing / FOOTING_SECONDS, 0.0)
	_footing += given
	return given


## The same for `cells` it would be moved back.
func _cells_given(cells: float) -> float:
	var pace := maxf(speed, 0.01)
	return _give_way(cells / pace) * pace


## Drags it back `cells` cells along its route, towards where it came from
## (not past its start).
func pull_back(cells: float) -> void:
	if route == null or _done:
		return
	distance = maxf(distance - _cells_given(cells) * _cell_length, 0.0)
	_lose_momentum()
	_move()


## Like pull_back(), but it slides there where you can see it.
func slide_back(cells: float) -> void:
	if route == null or _done:
		return
	var more := cells - _slide_left / _cell_length
	if more > 0.0:
		_slide_left += _cells_given(more) * _cell_length
	_lose_momentum()


## A blow knocks it `cells` back, if it has found its feet since the last one.
## Bosses stand firm.
func knock_back(cells: float) -> void:
	if boss or _knock_rest > 0.0:
		return
	_knock_rest = KNOCK_REST
	slide_back(cells)


## Whether it is on a ladder right now.
## Whether it is on a bridge deck (not on the ground). Ground effects (sprays,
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
	if flying:
		return false
	for climb in _climbs:
		if distance >= climb.x and distance < climb.y:
			return true
	return false


## The speed it has gained running straight on, as a share of its own speed.
func momentum() -> float:
	return minf(_straight_cells * momentum_per_cell, momentum_max)


## Counts `walked` (world units) towards its momentum, unless it turned, is on
## a ladder or was stopped.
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


## climb_speed on a ladder, else 1; times any slow.
func _speed_factor() -> float:
	if _held_left > 0.0:
		return 0.0
	var factor := _slow_factor if _slow_left > 0.0 else 1.0
	if coating != null:
		# The stronger of the two, like two slows.
		factor = minf(factor, coating.speed_factor())
	factor *= _region_effect(0)
	return climb_speed * factor if is_climbing() else factor


## Whether it is where towers can't aim at it.
func is_hidden() -> bool:
	return smoke.has(cell)


## The region rules on its cell (see RegionEffects): 0 for speed, 1 for
## damage taken. Not on a bridge over the region.
func _region_effect(which: int) -> float:
	if region_effects.is_empty() or on_deck():
		return 1.0
	var effect: PackedFloat32Array = region_effects.get(cell, PackedFloat32Array())
	if effect.is_empty():
		return 1.0
	return effect[which + 2] if flying else effect[which]


## Takes `amount` of `type` damage, changed by its weakness and resistance,
## climbing and exposure, and its armour if it is a `hit` (a single blow, not
## damage over time). `source` is the tally of the tower it comes from, if it
## comes from one: it gets the credit, and its level counts (level_factor())
## unless `by_level` is off, for what takes a share of health.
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
			# Others going up in flames may have killed it.
			if _done:
				return
	if is_climbing():
		amount *= climbing_damage_factor
	amount *= _exposed_factor
	amount *= _region_effect(1)
	if hit and armour > 0.0:
		amount = maxf(amount - armour, amount * Damage.ARMOUR_FLOOR)
	if not _bubble_carriers.is_empty():
		amount = _through_bubbles(amount, type)
		# A burst may have killed it.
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


## What is left of `amount` once the bubbles covering it have soaked up what
## they can. Lightning overloads them instead.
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


## Its bubble takes `amount`; returns what gets through as it breaks.
func _soak(amount: float) -> float:
	var soaked := minf(_bubble, amount)
	_bubble -= soaked
	if _bubble <= 0.0:
		_bubble_back = bubble_rebuild
	_show_bubble()
	return amount - soaked


## Kills it outright, whatever its health and defences (dragged under).
func kill(source: TowerTally = null) -> void:
	if not _done:
		if source != null:
			source.record(health)
			source.kills += 1
		health = 0.0
		# Dragged under: its cargo goes down with it.
		_die(false)


## Lightning struck it: it stays charged for `seconds`.
func charge(seconds: float) -> void:
	if _done:
		return
	_charge_left = maxf(_charge_left, seconds)
	if _charge_sign == null:
		_charge_sign = MeshInstance3D.new()
		_charge_sign.name = "Charge"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.10
		ring.outer_radius = 0.14
		ring.rings = 10
		ring.ring_segments = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.55, 0.85, 1.0)
		ring.material = material
		_charge_sign.mesh = ring
		_charge_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_charge_sign.position = Vector3(0.0, head_height + 0.12, 0.0)
		add_child(_charge_sign)
	_charge_sign.visible = true


func is_charged() -> bool:
	return _charge_left > 0.0


## Takes it off the road for good, neither killed nor through. It is done at
## once: what still reaches it this frame does nothing.
func turn_back() -> void:
	if _done:
		return
	_done = true
	remove_from_group(GROUP)
	set_physics_process(false)
	queue_free()


func _die(release_cargo: bool = true) -> void:
	_done = true
	remove_from_group(GROUP)
	died.emit(self)
	if death_effect != null and get_parent() != null:
		var effect := death_effect.instantiate() as Node3D
		get_parent().add_child(effect)
		effect.global_transform = global_transform
	if release_cargo and cargo_scene != null and cargo_count > 0:
		cargo_dropped.emit(self)
	queue_free()


## The water takes it: it is dead at once, and its body circles into `centre`
## (global) and sinks over `seconds`. Its cargo goes down with it.
func swallow(centre: Vector3, seconds: float) -> void:
	if _done:
		return
	_done = true
	remove_from_group(GROUP)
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


## The pulse of a healer: every heal_interval, every other enemy in reach
## heals, and a green ring shows.
func _heal_nearby(delta: float) -> void:
	if _heal_flash > 0.0:
		_heal_flash -= delta
		if _heal_ring != null:
			_heal_ring.visible = _heal_flash > 0.0
	_heal_wait -= delta
	if _heal_wait > 0.0:
		return
	_heal_wait = heal_interval
	var reach := heal_radius_cells * _cell_length
	var here := Vector2(global_position.x, global_position.z)
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as Enemy
		if other != null and other.heal_per_second <= 0.0 and other.is_alive() \
				and here.distance_to(Vector2(other.global_position.x, other.global_position.z)) <= reach:
			other.receive_healing(heal_per_second, heal_interval)
	_show_heal_ring()


func _show_heal_ring() -> void:
	if _heal_ring == null:
		_heal_ring = MeshInstance3D.new()
		_heal_ring.name = "HealRing"
		var ring := TorusMesh.new()
		ring.inner_radius = 0.92
		ring.outer_radius = 1.0
		ring.rings = 24
		ring.ring_segments = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(0.4, 1.0, 0.45, 0.6)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material = material
		_heal_ring.mesh = ring
		_heal_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_heal_ring.position = Vector3(0.0, 0.05, 0.0)
		add_child(_heal_ring)
	_size_heal_ring()
	_heal_ring.visible = true
	_heal_flash = 0.3


## The ring shows the real reach, whatever size the enemy is drawn at.
func _size_heal_ring() -> void:
	_heal_ring.scale = Vector3.ONE * heal_radius_cells * _cell_length / maxf(scale.x, 0.001)


## A see-through bubble while the shield holds, fainter as it wears down.
func _show_shield() -> void:
	if shield <= 0.0:
		return
	if _shield_bubble == null:
		_shield_bubble = MeshInstance3D.new()
		_shield_bubble.name = "Shield"
		var sphere := SphereMesh.new()
		sphere.radius = shield_radius
		sphere.height = shield_radius * 2.0
		sphere.radial_segments = 16
		sphere.rings = 8
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.4, 0.7, 1.0, 0.35)
		sphere.material = material
		_shield_bubble.mesh = sphere
		_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield_bubble.position = Vector3(0.0, aim_height, 0.0)
		add_child(_shield_bubble)
	var share := _shield / shield
	_shield_bubble.visible = share > 0.01
	(_shield_bubble.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = 0.1 + 0.3 * share


## The bubble at its real reach, fainter as it wears down (placeholder look).
func _show_bubble() -> void:
	if _bubble_mesh == null:
		_bubble_mesh = MeshInstance3D.new()
		_bubble_mesh.name = "Bubble"
		var sphere := SphereMesh.new()
		sphere.radial_segments = 24
		sphere.rings = 12
		sphere.radius = 1.0
		sphere.height = 2.0
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.75, 0.45, 1.0, 0.3)
		sphere.material = material
		_bubble_mesh.mesh = sphere
		_bubble_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bubble_mesh)
		_size_bubble()
	_bubble_mesh.visible = _bubble > 0.0
	(_bubble_mesh.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color.a = \
			0.1 + 0.2 * _bubble / bubble


## Its real reach, whatever size the enemy is drawn at.
func _size_bubble() -> void:
	_bubble_mesh.scale = Vector3.ONE * _bubble_reach() / maxf(scale.x, 0.001)


## A flash as big as the bubble was.
func _show_burst() -> void:
	var burst := BURST_SCENE.instantiate() as Impact
	burst.radius = _bubble_reach()
	get_parent().add_child(burst)
	burst.global_position = global_position


## A streak behind it, longer the more momentum it has (placeholder look).
func _show_trail() -> void:
	if _trail == null:
		_trail = MeshInstance3D.new()
		_trail.name = "Trail"
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.16
		cone.height = 1.0
		cone.radial_segments = 6
		cone.rings = 1
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(1.0, 0.45, 0.1, 0.7)
		cone.material = material
		_trail.mesh = cone
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_trail)
	var length := momentum() * 1.5
	_trail.visible = length > 0.1
	# Its point trails behind (+Z).
	_trail.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(
			Vector3(1.0, maxf(length, 0.01), 1.0)), Vector3(0.0, aim_height, 0.1 + length * 0.5))


func _move() -> void:
	var here := route.sample_baked(distance)
	var ahead := route.sample_baked(minf(distance + 0.1, route.get_baked_length()))
	position = here
	if _grid != null:
		cell = _grid.world_to_axial(here)
	# Face the way it walks, staying upright on steps.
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


## Plays the animation for what it's doing now (see animation_player).
func _animate() -> void:
	if animation_player == null:
		return
	var factor := _speed_factor()
	var wanted := walk_animation
	if waiting_at != HexGrid.NO_HEX:
		wanted = hack_animation
	elif factor <= 0.0:
		wanted = held_animation
	elif is_climbing() and animation_player.has_animation(climb_animation):
		wanted = climb_animation
	if not animation_player.has_animation(wanted):
		animation_player.stop()
		return
	var moving := wanted == walk_animation or wanted == climb_animation
	animation_player.speed_scale = factor * (1.0 + momentum()) if moving and scale_animation_speed else 1.0
	if animation_player.current_animation != wanted:
		animation_player.play(wanted)
