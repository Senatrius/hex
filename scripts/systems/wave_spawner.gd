class_name WaveSpawner
extends Node3D
## Sends waves of enemies down the road, from its open ends and hostile
## settlements to the camp. Road building is locked while a wave runs.
##
## Sieges: select a hostile (connected, not captured) settlement and press
## Besiege. That wave also brings its garrison out of it. Garrison enemies that
## reach the camp don't hurt it; they break the siege once siege_break of the
## garrison gets through, and the rest go back inside (full strength again next
## time). Killing the whole garrison captures the settlement (see
## RoadNetwork.capture()); capturing the last capital wins the island (most have
## only one). Where there are several, each one taken makes the waves tougher
## and pay more (see WaveProfile).
##
## Raiders: once the player holds a settlement (not the capital), every
## raider_every-th enemy coming out of each hostile settlement is a raider
## (open ends of the road send none, unless raider_sources says so). It heads
## for the nearest
## captured settlement along the road, raids it (no gold from it for
## raid_waves waves), then turns round and carries on to the camp like the
## rest. Garrisons never bring raiders.
##
## Enemies come in squads (see WaveSquads), a squad at a time from each spawn
## point in turn, with a pause after each that keeps the wave's overall pace.
##
## Also pays out every captured settlement's gold after each wave. The UI is a
## placeholder until there is a proper HUD.

## The next wave is about to start; nothing has changed yet.
signal wave_starting
signal wave_started(wave: int)
signal wave_finished(wave: int)
signal camp_destroyed
signal siege_won(site: MapSite)
signal siege_broken(site: MapSite)
## The last capital was captured.
signal island_captured
## A raider got to a captured settlement.
signal settlement_raided(site: MapSite)

enum RaiderSources {
	## Only enemies coming out of hostile settlements.
	HOSTILE_SETTLEMENTS,
	## Enemies from every spawn point, open ends of the road included.
	EVERY_SPAWN_POINT,
}
## An enemy (garrison and raiders included) just set off.
signal enemy_spawned(enemy: Enemy)
## Open ends were closed or opened again (see close_end()).
signal closed_ends_changed

@export var road_builder: RoadBuilder
## Pays out bounties and wave bonuses. Optional.
@export var treasury: Treasury
@export var enemy_scene: PackedScene = preload("res://scenes/enemy.tscn")
@export var camp_health: int = 20

@export_category("Waves")
## How this island's waves are made: kinds of enemy, difficulty, hand-made
## waves (see WaveProfile and WavePlan). None: the simple waves below, all
## enemy_scene, first_wave_size growing by wave_size_growth.
@export var profile: WaveProfile = preload("res://resources/waves/default.tres")
@export var first_wave_size: int = 5
## Extra enemies in every wave after the first (without a profile).
@export var wave_size_growth: int = 2
## Seconds per enemy of a wave, on average: a squad of 4 comes close together,
## and the next one 4 times this after it.
@export var spawn_interval: float = 0.5
## The same for a garrison coming out of its settlement: it charges.
@export var garrison_interval: float = 0.5
## Part of their bounty garrison troops pay: taking the settlement is the prize.
@export_range(0.0, 1.0, 0.05) var garrison_bounty: float = 0.5
## Gap between the enemies of a squad, in cells.
@export var squad_spacing_cells: float = 0.28
## Squad size for garrisons, raiders and enemies without an EnemyKind (kinds
## have their own).
@export_range(1, 12) var squad_size: int = 4
## Extra enemies for every open end past the first, as a part of the wave:
## with p = 0.2 a wave of 30 over 2 ends is 36, 18 from each. Branching
## spreads enemies out but brings more of them.
@export_range(0.0, 1.0, 0.01) var branch_penalty: float = 0.2
## Gap between the enemies a cart spills when it breaks, in cells.
@export var cargo_spacing_cells: float = 0.25
## Gold for clearing a wave.
@export var wave_bonus: int = 5
## Part of a garrison that must get through to the camp to break the siege.
@export_range(0.05, 1.0, 0.01) var siege_break: float = 0.3

@export_category("Raiders")
@export var raider_scene: PackedScene = preload("res://scenes/raider.tscn")
## Every this many enemies of a wave, one is a raider (while the player holds
## a settlement). 0: no raiders.
@export_range(0, 20) var raider_every: int = 5
## Waves a raided settlement pays no gold for (this one included).
@export_range(1, 10) var raid_waves: int = 2
## Where raiders come from. Only hostile settlements by default: an open end
## laid right next to a captured settlement would otherwise raid it at once.
@export var raider_sources: RaiderSources = RaiderSources.HOSTILE_SETTLEMENTS

## The numbers of enemies and how waves get harder. Set by IslandScene, with
## the difficulty the player chose.
var balance: GameBalance = GameBalance.usual()
var difficulty := Difficulty.new()
## The current (or last finished) wave; 0 before the first.
var wave := 0
var running := false
## Open ends the player may close for the next wave (a building's doing; see
## close_end()).
var max_closed_ends := 0:
	set(value):
		max_closed_ends = value
		if _closed_ends.size() > value:
			_closed_ends.resize(value)
			closed_ends_changed.emit()
		if is_node_ready():
			_refresh_ui()
## Enemies on top of every wave: each is (wave number) -> Array[WaveGroup].
## Call refresh_preview() after changing it.
var extra_groups: Array[Callable] = []
## Prepares each defender coming out of a besieged settlement: (site, enemy),
## before it is toughened and enters the tree.
var garrison_setup: Callable
## The ends closed for the next (or this) wave, as end_key()s.
var _closed_ends: Array[Array] = []

var _to_spawn := 0
## The squads still to come from each route (same order as _routes).
var _route_squads: Array[Array] = []
## What is left of the squad coming out now, the route it comes from, whether
## it is the garrison's, and the seconds left of its share of the wave.
var _squad: Array = []
var _squad_route := 0
var _squad_garrison := false
var _squad_time := 0.0
## How fast the current squad walks (see _pace_of()).
var _squad_pace := 0.0
var _plan: WavePlan
var _spawn_timer := 0.0
var _alive := 0
## One route per open end of the road; spawns take turns between them.
var _routes: Array[RoadNetwork.Route] = []
## The raiders' version of each route (same order; null where that route
## sends no raiders), or empty with nothing to raid.
var _raid_routes: Array[RoadNetwork.Route] = []
var _next_route := 0
var _enemies: Node3D
var _status: Label
## The next wave's enemies; the tooltip has the few after it.
var _preview: Label
## How many waves after the next the preview's tooltip lists.
const PREVIEW_AHEAD := 4
var _start_button: Button
## The settlement being besieged, or null.
var _siege: MapSite
var _siege_route: RoadNetwork.Route
var _garrison_to_spawn := 0
var _garrison_alive := 0
## Gold earned from the garrison that isn't a whole piece yet.
var _part_gold := 0.0
## Garrison enemies that got through to the camp this siege.
var _breaches := 0
var _besiege_button: Button
var _close_button: Button
var _message := ""


func _ready() -> void:
	_enemies = Node3D.new()
	# Drawn smoothly between the steps they move in (see GameSpeed).
	_enemies.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
	_enemies.name = "Enemies"
	add_child(_enemies)
	_build_ui()
	road_builder.road_changed.connect(_drop_lost_ends)
	road_builder.road_changed.connect(_refresh_ui)
	road_builder.selector.hex_selected.connect(func(_hex: Vector2i) -> void: _refresh_ui())
	road_builder.selector.selection_cleared.connect(_refresh_ui)
	_refresh_ui()


func _physics_process(delta: float) -> void:
	if not running:
		return
	if _to_spawn > 0 or _garrison_to_spawn > 0:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer += _spawn_next()
	elif _alive == 0:
		_finish_wave()


func can_start_wave() -> bool:
	var road := road_builder.network
	return not running and camp_health > 0 and road != null and not _spawn_points().is_empty() \
			and road_builder.has_played_this_break()


## The hostile settlement selected on the map, which can be besieged, or null.
func besiegeable_site() -> MapSite:
	var road := road_builder.network
	var hex := road_builder.selector.selected_hex
	if road == null or not road.site_cells.has(hex):
		return null
	var index: int = road.site_cells[hex]
	return road_builder.map.sites[index] if road.hostile_sites().has(index) else null


## How many enemies wave `number` has with `ends` open ends: the base size,
## plus branch_penalty of it for every end past the first.
func wave_size(number: int, ends: int) -> int:
	if profile == null:
		var base := first_wave_size + (number - 1) * wave_size_growth
		return roundi(base * _branch_factor(ends))
	var total := 0
	for group in wave_groups(number, ends):
		total += group.count
	return total


## The plan making this island's waves from `profile` (null without one).
func plan() -> WavePlan:
	if profile == null:
		return null
	if _plan == null or _plan.profile != profile:
		_plan = WavePlan.new(profile)
	return _plan


## The enemies of wave `number` with `ends` spawn points, kind by kind: the
## plan's, each group grown by the branching extra (see branch_penalty).
## Without a profile, one group of enemy_scene's kind (no EnemyKind).
func wave_groups(number: int, ends: int) -> Array[WaveGroup]:
	var groups: Array[WaveGroup] = []
	if profile == null:
		var only := WaveGroup.new()
		only.count = wave_size(number, ends)
		groups.append(only)
		return groups
	var factor := _branch_factor(ends)
	for group in plan().wave(number):
		var grown := WaveGroup.new()
		grown.kind = group.kind
		# Bosses come alone however many ends the road has.
		var share := 1.0 if group.kind.stat(&"boss") else factor
		grown.count = maxi(roundi(group.count * share), 1)
		groups.append(grown)
	for more in extra_groups:
		for extra: WaveGroup in more.call(number):
			var same := groups.filter(func(group: WaveGroup) -> bool: return group.kind == extra.kind)
			if same.is_empty():
				groups.append(extra)
			else:
				(same[0] as WaveGroup).count += extra.count
	return groups


## Call after extra_groups changes.
func refresh_preview() -> void:
	_refresh_ui()


## What tells an open end apart from the others while the road stays as it is.
static func end_key(exit: RoadNetwork.Exit) -> Array:
	return [exit.cell, exit.node.deck, exit.direction]


## The road's open ends enemies come from: all but the closed ones.
func spawning_ends() -> Array[RoadNetwork.Exit]:
	return road_builder.network.open_exits().filter(
			func(exit: RoadNetwork.Exit) -> bool: return not is_closed(exit))


func is_closed(exit: RoadNetwork.Exit) -> bool:
	return _closed_ends.has(end_key(exit))


## Whether `exit` can be closed for the next wave: between waves, with a
## closure left, and only while enemies still have somewhere to come from.
func can_close_end(exit: RoadNetwork.Exit) -> bool:
	return not running and not is_closed(exit) and _closed_ends.size() < max_closed_ends \
			and _spawn_points().size() > 1


## Closes `exit` for the next wave: nothing comes from it, and its share goes
## to the other spawn points.
func close_end(exit: RoadNetwork.Exit) -> void:
	if can_close_end(exit):
		_closed_ends.append(end_key(exit))
		_ends_changed()


## Opens `exit` again.
func reopen_end(exit: RoadNetwork.Exit) -> void:
	if not running and is_closed(exit):
		_closed_ends.erase(end_key(exit))
		_ends_changed()


## The open end selected on the map (its road cell, or the cell it points at),
## or null.
func selected_end() -> RoadNetwork.Exit:
	var road := road_builder.network
	var hex := road_builder.selector.selected_hex
	if road == null or hex == HexGrid.NO_HEX:
		return null
	var found: RoadNetwork.Exit = null
	for exit in road.open_exits():
		if exit.target == hex:
			return exit
		if exit.cell == hex and found == null:
			found = exit
	return found


func _ends_changed() -> void:
	closed_ends_changed.emit()
	# Scouts and the like count per spawn point.
	road_builder.refresh()


## Forgets closed ends the road no longer has, and all of them if that would
## leave enemies nowhere to come from.
func _drop_lost_ends() -> void:
	if _closed_ends.is_empty() or running:
		return
	var keys := road_builder.network.open_exits().map(end_key)
	var before := _closed_ends.size()
	_closed_ends = _closed_ends.filter(func(key: Array) -> bool: return keys.has(key))
	if _spawn_points().is_empty():
		_closed_ends.clear()
	if _closed_ends.size() < before:
		closed_ends_changed.emit()


## What enemies' health is multiplied by in wave `number`.
func health_factor(number: int) -> float:
	if profile == null:
		return difficulty.enemy_health
	return profile.health_factor(number, balance) * difficulty.enemy_health \
			* (1.0 + profile.health_per_capital * capitals_taken())


## Towers below this do less damage to wave `number`'s enemies.
func enemy_level(number: int) -> int:
	return profile.enemy_level(number, balance) if profile != null else 1


## What the gold enemies pay is multiplied by.
func pay_factor() -> float:
	if profile == null:
		return difficulty.kill_gold
	return difficulty.kill_gold * (1.0 + profile.pay_per_capital * capitals_taken())


func capital_count() -> int:
	return road_builder.map.sites.filter(func(site: MapSite) -> bool: return site.is_capital()).size()


func capitals_taken() -> int:
	var road := road_builder.network
	if road == null:
		return 0
	return road.captured.keys().filter(
			func(index: int) -> bool: return road.sites[index].is_capital()).size()


## The kinds of wave `number`'s enemies with `ends` spawn points, in order,
## before they form squads: every kind spread through the wave. Null is
## enemy_scene (no profile).
func wave_queue(number: int, ends: int) -> Array[EnemyKind]:
	var slots: Array = []  # [position, order, kind]
	var order := 0
	for group in wave_groups(number, ends):
		for i in group.count:
			slots.append([(i + 0.5) / group.count, order, group.kind])
			order += 1
	slots.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var queue: Array[EnemyKind] = []
	for slot: Array in slots:
		queue.append(slot[2])
	return queue


## Deals `queue` out to the routes in turn, so each gets an equal share (the
## one forecast() shows), picks the raiders, and forms each route's squads.
func _form_squads(queue: Array[EnemyKind]) -> void:
	_route_squads.clear()
	for route in _routes.size():
		var orders: Array[SpawnOrder] = []
		var raids := not _raid_routes.is_empty() and _raid_routes[route] != null
		for i in range(route, queue.size(), _routes.size()):
			orders.append(SpawnOrder.new(queue[i], raids and is_raider(orders.size())))
		_route_squads.append(WaveSquads.form(orders, squad_size))


## "8 Grunts, 3 Runners" for wave `number` with the current spawn points, and
## with `defences` each kind's weaknesses too.
func wave_summary(number: int, defences: bool = false) -> String:
	var parts: PackedStringArray = []
	for group in wave_groups(number, maxi(_spawn_points().size(), 1)):
		var name := group.kind.display_name if group.kind != null else "Enemy"
		var part := "%d %s%s" % [group.count, name, "" if group.count == 1 else "s"]
		if defences and group.kind != null and not group.kind.defences(balance).is_empty():
			part += " (%s)" % group.kind.defences(balance)
		parts.append(part)
	return ", ".join(parts)


func _branch_factor(ends: int) -> float:
	return 1.0 + branch_penalty * maxi(ends - 1, 0)


## How many enemies the next wave sends from each spawn point (an open end's
## cell, or a hostile settlement's anchor cell), without any siege garrison.
## The same split start_wave() makes: routes taken in turn.
func forecast() -> Dictionary[Vector2i, int]:
	var counts: Dictionary[Vector2i, int] = {}
	var points := _spawn_points()
	if points.is_empty():
		return counts
	var total := wave_size(wave + 1, points.size())
	for i in points.size():
		@warning_ignore("integer_division")
		var share := total / points.size() + (1 if i < total % points.size() else 0)
		counts[points[i]] = counts.get(points[i], 0) + share
	return counts


## How many of forecast()'s enemies from each spawn point are raiders.
func forecast_raiders() -> Dictionary[Vector2i, int]:
	var raiders: Dictionary[Vector2i, int] = {}
	var road := road_builder.network
	if road == null or raider_every <= 0 or raid_targets().is_empty():
		return raiders
	var points := _spawn_points()
	if points.is_empty():
		return raiders
	var open_ends := spawning_ends().size()
	var total := wave_size(wave + 1, points.size())
	for i in points.size():
		if not _sends_raiders(i >= open_ends):
			continue
		@warning_ignore("integer_division")
		var share := total / points.size() + (1 if i < total % points.size() else 0)
		var count := 0
		for n in share:
			if is_raider(n):
				count += 1
		if count > 0:
			raiders[points[i]] = raiders.get(points[i], 0) + count
	return raiders


## Where the next wave spawns, in spawn order: open ends' cells, then hostile
## settlements' anchor cells.
func _spawn_points() -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var road := road_builder.network
	if road == null:
		return points
	for exit in spawning_ends():
		points.append(exit.cell)
	for index in road.hostile_sites():
		points.append(road.sites[index].anchor())
	return points


## Starts the next wave, with `site`'s garrison coming out of it as well (a
## siege) if one is given.
func start_wave(site: MapSite = null) -> void:
	if not can_start_wave():
		return
	wave_starting.emit()
	var road := road_builder.network
	_routes.clear()
	# One route per open end (a fork's cell has one per open exit) and hostile
	# settlement, taken in turn, so each gets an equal share of the wave. A
	# besieged settlement sends its garrison instead.
	for exit in spawning_ends():
		_routes.append(road.route_from_cell(exit.node))
	var open_ends := _routes.size()
	for index in road.hostile_sites():
		if site == null or index != site.index:
			_routes.append(road.route_from_site(index))
	_raid_routes.clear()
	var targets := raid_targets()
	if raider_every > 0 and not targets.is_empty():
		for i in _routes.size():
			_raid_routes.append(road.raid_route(_routes[i], targets)
					if _sends_raiders(i >= open_ends) else null)
	_siege = site
	_garrison_to_spawn = 0
	_garrison_alive = 0
	_part_gold = 0.0
	_breaches = 0
	_message = ""
	if site != null:
		_siege_route = road.route_from_site(site.index)
		_garrison_to_spawn = site.garrison()
	_next_route = 0
	wave += 1
	running = true
	var queue := wave_queue(wave, _routes.size()) if not _routes.is_empty() else ([] as Array[EnemyKind])
	_form_squads(queue)
	_to_spawn = queue.size()
	_squad.clear()
	_squad_garrison = false
	_spawn_timer = 0.0
	road_builder.building_enabled = false
	_refresh_ui()
	wave_started.emit(wave)


## Besieges the selected hostile settlement (see besiegeable_site()).
func besiege() -> void:
	var site := besiegeable_site()
	if site != null:
		start_wave(site)


## Spawns the next enemy, and returns the seconds until the one after it: a
## short gap within a squad, a pause after its last.
func _spawn_next() -> float:
	if _squad.is_empty():
		_next_squad()
	var order: SpawnOrder = _squad.pop_front()
	var enemy: Enemy
	if _squad_garrison:
		_garrison_to_spawn -= 1
		_garrison_alive += 1
		enemy = _spawn(_siege_route, true)
	else:
		_to_spawn -= 1
		if order.raider:
			enemy = _spawn(_raid_routes[_squad_route], false, true)
		else:
			enemy = _spawn(_routes[_squad_route], false, false,
					order.kind.scene if order.kind != null else enemy_scene, _escort_pace(order))
	var wait := _squad_time
	if not _squad.is_empty():
		wait = minf(squad_spacing_cells / maxf(enemy.speed, 0.01),
				garrison_interval if _squad_garrison else spawn_interval)
	_squad_time -= wait
	return wait


## Takes the next squad: garrison and wave take turns while both have some,
## and so do the wave's routes.
func _next_squad() -> void:
	_squad_garrison = _garrison_to_spawn > 0 and (_to_spawn == 0 or not _squad_garrison)
	if _squad_garrison:
		for i in mini(squad_size, _garrison_to_spawn):
			_squad.append(SpawnOrder.new())
	else:
		while _route_squads[_next_route].is_empty():
			_next_route = (_next_route + 1) % _routes.size()
		_squad = _route_squads[_next_route].pop_front()
		_squad_route = _next_route
		_next_route = (_next_route + 1) % _routes.size()
	_squad_time = _squad.size() * (garrison_interval if _squad_garrison else spawn_interval)
	_squad_pace = _pace_of(_squad)


## The speed of the slowest in `squad`, not counting escorts (0 = nobody).
func _pace_of(squad: Array) -> float:
	var pace := INF
	for order: SpawnOrder in squad:
		if order.kind != null and order.kind.escort:
			continue
		var packed := raider_scene if order.raider else (order.kind.scene if order.kind != null else enemy_scene)
		pace = minf(pace, balance.stat_of(packed, &"speed"))
	return pace if pace < INF else 0.0


## The speed `order` walks at to stay with the squad it escorts, or 0 for its
## own.
func _escort_pace(order: SpawnOrder) -> float:
	if order.kind == null or not order.kind.escort:
		return 0.0
	return minf(_squad_pace, order.kind.escort_top_speed)


func _spawn(way: RoadNetwork.Route, garrison: bool, raider: bool = false,
		scene: PackedScene = null, pace: float = 0.0) -> Enemy:
	var packed := raider_scene if raider else (scene if scene != null else enemy_scene)
	var enemy := balance.make(packed) as Enemy
	enemy.garrison = garrison
	if pace > 0.0:
		enemy.speed = pace
	if raider:
		enemy.raid_site = way.raid_site
		enemy.raid_distance = way.raid_distance
		enemy.raided.connect(_on_enemy_raided)
	if garrison and garrison_setup.is_valid():
		garrison_setup.call(_siege, enemy)
	_add(enemy)
	if garrison:
		# Garrison troops are a little bigger, so they stand out.
		enemy.size_factor = 1.25
	var grid := road_builder.map.grid
	enemy.start(way.curve, HexGrid.SQRT3 * grid.hex_size, grid, way.climbs, way.decks)
	_counted(enemy)
	return enemy


## Toughens `enemy` for this wave, wires it up and puts it in the world.
func _add(enemy: Enemy) -> void:
	# Tougher every wave (see WaveProfile.health_growth).
	var is_defender := enemy.garrison and _siege != null
	var strength := _siege.garrison_toughness(wave) if is_defender else wave
	enemy.toughen(health_factor(strength))
	enemy.level = enemy_level(strength)
	enemy.reached_camp.connect(_on_enemy_reached_camp)
	enemy.died.connect(_on_enemy_died)
	enemy.cargo_dropped.connect(_release_cargo)
	# Routes are in map space, so the enemies live there too.
	_enemies.global_transform = road_builder.map.global_transform
	_enemies.add_child(enemy)


func _counted(enemy: Enemy) -> void:
	_alive += 1
	enemy_spawned.emit(enemy)


## A cart broke open: its cargo walks on from where it fell, in a short file
## behind it. Called while the cart dies, so the wave never looks over.
func _release_cargo(cart: Enemy) -> void:
	for i in cart.cargo_count:
		var enemy := balance.make(cart.cargo_scene) as Enemy
		_add(enemy)
		enemy.follow(cart, cargo_spacing_cells * i)
		_counted(enemy)


func _on_enemy_reached_camp(enemy: Enemy) -> void:
	_alive -= 1
	if enemy.garrison:
		_garrison_alive -= 1
		if _siege != null:
			_breaches += 1
			if _breaches >= breaches_to_break(_siege):
				_break_siege()
		_refresh_ui()
		return
	camp_health = maxi(camp_health - enemy.camp_damage, 0)
	_refresh_ui()
	if camp_health == 0 and running:
		_lose()


func _on_enemy_died(enemy: Enemy) -> void:
	_alive -= 1
	if treasury != null:
		treasury.earn(_pay(enemy))
	if enemy.garrison:
		_garrison_alive -= 1
		if _siege != null and _garrison_to_spawn == 0 and _garrison_alive == 0:
			_win_siege()


## What `enemy` pays (the garrison's only garrison_bounty of it), in whole gold:
## what is left over goes to the next one.
func _pay(enemy: Enemy) -> int:
	_part_gold += enemy.bounty * pay_factor() * (garrison_bounty if enemy.garrison else 1.0)
	# A sum of parts can end up a hair below the whole.
	var whole := floori(_part_gold + 0.0001)
	_part_gold -= whole
	return whole


## Garrison enemies that must reach the camp to break a siege of `site`.
func breaches_to_break(site: MapSite) -> int:
	return maxi(ceili(site.garrison() * siege_break), 1)


func _win_siege() -> void:
	var site := _siege
	_siege = null
	var road := road_builder.network
	road.capture(site.index)
	# Its connection can't be taken back any more.
	road.lock()
	_message = "Settlement captured! Click it to add a building."
	if not site.kind_name.is_empty():
		_message = "%s captured! Click it to add a building." % site.kind_name
	road_builder.refresh()
	siege_won.emit(site)
	if site.is_capital():
		var left := capital_count() - capitals_taken()
		if left > 0:
			_message = "A capital is yours, and the enemy is angry: tougher waves that pay more. %d left." % left
		else:
			_message = "The capital is yours: island captured!"
			island_captured.emit()
	_refresh_ui()


## Too much of the garrison got through: the rest go back inside, and the
## settlement stays hostile (at full strength next time).
func _break_siege() -> void:
	var site := _siege
	_siege = null
	_garrison_to_spawn = 0
	if _squad_garrison:
		_squad.clear()
	for node in _enemies.get_children():
		var enemy := node as Enemy
		if enemy != null and enemy.garrison and enemy.is_alive():
			enemy.queue_free()
			enemy.remove_from_group(Enemy.GROUP)
			_alive -= 1
	_garrison_alive = 0
	_message = "The siege was broken."
	siege_broken.emit(site)
	_refresh_ui()


## Adds a sentence to the status line.
func add_message(text: String) -> void:
	_message = (_message + " " + text).strip_edges()
	_refresh_ui()


## Gold the captured settlements pay after a wave (raided ones pay nothing).
func settlement_income() -> int:
	var income := 0
	var road := road_builder.network
	if road == null:
		return income
	for index in road.captured:
		var site := road_builder.map.sites[index] if index < road_builder.map.sites.size() else null
		if site != null and site.is_settlement() and site.raided_waves <= 0:
			income += site.reward()
	return income


## The settlements raiders go for: captured ones, but not the capital.
func raid_targets() -> Array[int]:
	var targets: Array[int] = []
	var road := road_builder.network
	if road == null:
		return targets
	for index in road.captured:
		if index < road.sites.size() and road.sites[index].is_settlement() \
				and not road.sites[index].is_capital():
			targets.append(index)
	return targets


## Whether the `n`th enemy (from 0) a spawn point sends this wave is a
## raider, given something to raid and a spawn point that sends raiders.
func is_raider(n: int) -> bool:
	return raider_every > 0 and (n + 1) % raider_every == 0


## Whether a spawn point sends raiders: a hostile settlement (`settlement`)
## or, with EVERY_SPAWN_POINT, an open end too.
func _sends_raiders(settlement: bool) -> bool:
	return settlement or raider_sources == RaiderSources.EVERY_SPAWN_POINT


func _on_enemy_raided(enemy: Enemy) -> void:
	var road := road_builder.network
	var site := road.sites[enemy.raid_site]
	site.raided_waves = raid_waves
	_message = "Raiders hit a settlement: no gold from it, and its buildings do nothing, for %d waves." % raid_waves
	road_builder.refresh()
	_refresh_ui()
	settlement_raided.emit(site)


func _finish_wave() -> void:
	running = false
	_siege = null
	if treasury != null:
		treasury.earn(wave_bonus + settlement_income())
	# A raid's waves count down after each wave's pay.
	for site in road_builder.map.sites:
		site.raided_waves = maxi(site.raided_waves - 1, 0)
	if not _closed_ends.is_empty():
		_closed_ends.clear()
		closed_ends_changed.emit()
	road_builder.building_enabled = true
	_refresh_ui()
	wave_finished.emit(wave)


func _lose() -> void:
	running = false
	_to_spawn = 0
	_route_squads.clear()
	_squad.clear()
	for enemy in _enemies.get_children():
		enemy.queue_free()
	_alive = 0
	_refresh_ui()
	camp_destroyed.emit()


## Placeholder UI: wave and camp health, plus a start button.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "WaveUI"
	add_child(layer)
	var box := HBoxContainer.new()
	box.position = Vector2(16, 16)
	layer.add_child(box)
	_start_button = Button.new()
	_start_button.text = "Start wave"
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.pressed.connect(func() -> void: start_wave())
	box.add_child(_start_button)
	_besiege_button = Button.new()
	_besiege_button.focus_mode = Control.FOCUS_NONE
	_besiege_button.pressed.connect(besiege)
	box.add_child(_besiege_button)
	_close_button = Button.new()
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(func() -> void:
		var exit := selected_end()
		if exit != null and is_closed(exit):
			reopen_end(exit)
		elif exit != null:
			close_end(exit))
	box.add_child(_close_button)
	_status = Label.new()
	box.add_child(_status)
	_preview = Label.new()
	# Hover for the waves after it.
	_preview.mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(_preview)


func _refresh_ui() -> void:
	_start_button.disabled = not can_start_wave()
	var target := besiegeable_site()
	_besiege_button.visible = target != null and not running
	if target != null:
		_besiege_button.text = "Besiege (garrison %d)" % target.garrison()
		_besiege_button.tooltip_text = "Its defenders are as tough as the enemies of wave %d." \
				% target.garrison_toughness(wave + 1)
		_besiege_button.disabled = not can_start_wave()
	var end := selected_end() if max_closed_ends > 0 and not running else null
	_close_button.visible = end != null
	if end != null:
		_close_button.text = "Open this end" if is_closed(end) else "Barricade this end"
		_close_button.disabled = not is_closed(end) and not can_close_end(end)
	var state := ""
	if camp_health == 0:
		state = "  The camp has fallen."
	elif running and _siege != null:
		state = "  Siege: %d of %d defenders left, siege broken at %d/%d" % [
				_garrison_to_spawn + _garrison_alive, _siege.garrison(), _breaches,
				breaches_to_break(_siege)]
	elif running:
		state = "  Wave in progress..."
	if _message != "":
		state += "  " + _message
	var income := settlement_income()
	if income > 0:
		state += "  Settlements +%d gold per wave" % income
	_status.text = "  Wave %d   Camp health %d%s" % [wave, camp_health, state]
	_preview.visible = not running and camp_health > 0
	if _preview.visible:
		var level := enemy_level(wave + 1)
		_preview.text = "  Next%s: %s" % [" (level %d)" % level if level > 1 else "", wave_summary(wave + 1)]
		var later: PackedStringArray = ["Wave %d: %s" % [wave + 1, wave_summary(wave + 1, true)]]
		for ahead in range(2, PREVIEW_AHEAD + 2):
			later.append("Wave %d: %s" % [wave + ahead, wave_summary(wave + ahead)])
		if level > 1:
			later.append("Towers below level %d do %d%% less damage to them for every level missing (%d%% at most)."
					% [level, roundi(Damage.LEVEL_LOSS * 100.0), roundi(Damage.MOST_LEVEL_LOSS * 100.0)])
		_preview.tooltip_text = "\n".join(later)


## The state between waves.
func save_state() -> Dictionary:
	var raided := {}
	for site in road_builder.map.sites:
		if site.raided_waves > 0:
			raided[site.index] = site.raided_waves
	return {
		"wave": wave,
		"camp_health": camp_health,
		"closed_ends": _closed_ends,
		"raided": raided,
	}


func load_state(state: Dictionary) -> void:
	wave = state["wave"]
	camp_health = state["camp_health"]
	_closed_ends.assign(state["closed_ends"])
	for index: int in state["raided"]:
		road_builder.map.sites[index].raided_waves = state["raided"][index]
	closed_ends_changed.emit()
	_refresh_ui()
