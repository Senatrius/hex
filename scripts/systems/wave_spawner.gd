class_name WaveSpawner
extends Node3D

signal wave_starting
signal wave_started(wave: int)
signal wave_finished(wave: int)
signal camp_destroyed
signal siege_won(site: MapSite)
signal siege_broken(site: MapSite)
signal island_captured
signal settlement_raided(site: MapSite)

signal enemy_spawned(enemy: Enemy)
signal closed_ends_changed
signal waves_changed

@export var road_builder: RoadBuilder
@export var treasury: Treasury

@export_category("Waves")
## How this island's waves are made: kinds of enemy, difficulty, hand-made
## waves (see WaveProfile and WavePlan).
@export var profile: WaveProfile = preload("res://resources/waves/default.tres")
## Extra enemies for every open end past the first, as a part of the wave:
## with p = 0.2 a wave of 30 over 2 ends is 36, 18 from each. Branching
## spreads enemies out but brings more of them.
@export_range(0.0, 1.0, 0.01) var branch_penalty: float = 0.2
## Gap between the enemies a cart spills when it breaks, in cells.
@export var cargo_spacing_cells: float = 0.25
## Part of a garrison that must get through to the camp to break the siege.
@export_range(0.05, 1.0, 0.01) var siege_break: float = 0.3

@export_category("Raiders")
@export var raider_scene: PackedScene = preload("res://scenes/raider.tscn")
## Every this many enemies of a wave, one is a raider (while the player holds
## a settlement). 0: no raiders.
@export_range(0, 20) var raider_every: int = 5
## Waves a raided settlement pays no gold for (this one included).
@export_range(1, 10) var raid_waves: int = 2

var balance: GameBalance = GameBalance.usual()
var difficulty := Difficulty.new()
var camp_health := 20
var wave := 0
var running := false
var max_closed_ends := 0:
	set(value):
		max_closed_ends = value
		if _closed_ends.size() > value:
			_closed_ends.resize(value)
			closed_ends_changed.emit()
		if is_node_ready():
			_refresh_ui()
var extra_groups: Array[Callable] = []
var garrison_setup: Callable
var _closed_ends: Array[Array] = []

var _to_spawn := 0
var _route_squads: Array[Array] = []
var _squad: Array = []
var _squad_route := 0
var _squad_garrison := false
var _squad_time := 0.0
var _squad_pace := 0.0
var _plan: WavePlan
var _spawn_timer := 0.0
var _alive := 0
var _routes: Array[RoadNetwork.Route] = []
var _raid_routes: Array[RoadNetwork.Route] = []
var _next_route := 0
var _enemies: Node3D
var _status: Label
var _start_button: Button
var _siege: MapSite
var _siege_route: RoadNetwork.Route
var _garrison_squads: Array[Array] = []
var _garrison_to_spawn := 0
var _garrison_alive := 0
var _part_gold := 0.0
var _breaches := 0
var _besiege_button: Button
var _close_button: Button
var _message := ""


func _ready() -> void:
	_enemies = Node3D.new()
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


func besiegeable_site() -> MapSite:
	var road := road_builder.network
	var hex := road_builder.selector.selected_hex
	if road == null or not road.site_cells.has(hex):
		return null
	var index: int = road.site_cells[hex]
	return road_builder.map.sites[index] if road.hostile_sites().has(index) else null


func plan() -> WavePlan:
	if _plan == null or _plan.profile != profile:
		_plan = WavePlan.new(profile)
	return _plan


func wave_groups(number: int, ends: int) -> Array[WaveGroup]:
	var groups: Array[WaveGroup] = []
	var factor := _branch_factor(ends)
	for group in plan().wave(number):
		groups.append(group.times(1.0 if group.kind.guards_bosses or group.kind.stat(&"boss") else factor))
	for more in extra_groups:
		for extra: WaveGroup in more.call(number):
			WaveGroup.add(groups, extra)
	return groups


func refresh_preview() -> void:
	waves_changed.emit()


static func end_key(exit: RoadNetwork.Exit) -> Array:
	return [exit.cell, exit.node.deck, exit.direction]


func spawning_ends() -> Array[RoadNetwork.Exit]:
	return road_builder.network.open_exits().filter(
			func(exit: RoadNetwork.Exit) -> bool: return not is_closed(exit))


func is_closed(exit: RoadNetwork.Exit) -> bool:
	return _closed_ends.has(end_key(exit))


func can_close_end(exit: RoadNetwork.Exit) -> bool:
	return not running and not is_closed(exit) and _closed_ends.size() < max_closed_ends \
			and _spawn_points().size() > 1


func close_end(exit: RoadNetwork.Exit) -> void:
	if can_close_end(exit):
		_closed_ends.append(end_key(exit))
		_ends_changed()


func reopen_end(exit: RoadNetwork.Exit) -> void:
	if not running and is_closed(exit):
		_closed_ends.erase(end_key(exit))
		_ends_changed()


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
	road_builder.refresh()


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


func health_factor(number: int) -> float:
	return profile.health_factor(number, balance) * difficulty.enemy_health \
			* (1.0 + profile.health_per_capital * capitals_taken())


func enemy_level(number: int) -> int:
	return profile.enemy_level(number, balance)


func pay_factor() -> float:
	return difficulty.kill_gold * (1.0 + profile.pay_per_capital * capitals_taken())


func capital_count() -> int:
	return road_builder.map.sites.filter(func(site: MapSite) -> bool: return site.is_capital()).size()


func capitals_taken() -> int:
	var road := road_builder.network
	if road == null:
		return 0
	return road.captured.keys().filter(
			func(index: int) -> bool: return road.sites[index].is_capital()).size()


func wave_queue(number: int, ends: int) -> Array[EnemyKind]:
	var slots: Array = []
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


func _deal(queue: Array[EnemyKind], ends: int) -> Array[Array]:
	var shares: Array[Array] = []
	for end in ends:
		shares.append([])
	var with_bosses: Array[Array] = []
	var guards: Array[EnemyKind] = []
	var next := 0
	for kind in queue:
		if kind.guards_bosses:
			guards.append(kind)
			continue
		shares[next].append(kind)
		if kind.stat(&"boss"):
			with_bosses.append(shares[next])
		next = (next + 1) % ends
	for i in guards.size():
		var share: Array = shares[(next + i) % ends] if with_bosses.is_empty() \
				else with_bosses[i % with_bosses.size()]
		share.append(guards[i])
	return shares


func _form_squads(queue: Array[EnemyKind]) -> void:
	_route_squads.clear()
	var shares := _deal(queue, _routes.size())
	for route in _routes.size():
		var orders: Array[SpawnOrder] = []
		var raids := not _raid_routes.is_empty() and _raid_routes[route] != null
		for kind: EnemyKind in shares[route]:
			var may_raid: bool = raids and not (kind.guards_bosses or kind.stat(&"boss"))
			orders.append(SpawnOrder.new(kind, may_raid and is_raider(orders.size())))
		_route_squads.append(WaveSquads.form(orders, balance.squad_size))


func coming_groups(number: int) -> Array[WaveGroup]:
	return wave_groups(number, maxi(_spawn_points().size(), 1))


func _branch_factor(ends: int) -> float:
	return 1.0 + branch_penalty * maxi(ends - 1, 0)


func forecast() -> Dictionary[Vector3, int]:
	var counts: Dictionary[Vector3, int] = {}
	var points := _spawn_points()
	if points.is_empty():
		return counts
	var shares := _deal(wave_queue(wave + 1, points.size()), points.size())
	for i in points.size():
		counts[points[i]] = counts.get(points[i], 0) + shares[i].size()
	return counts


func forecast_raiders() -> Dictionary[Vector3, int]:
	var raiders: Dictionary[Vector3, int] = {}
	var road := road_builder.network
	if road == null or raider_every <= 0 or raid_targets().is_empty():
		return raiders
	var points := _spawn_points()
	if points.is_empty():
		return raiders
	var open_ends := spawning_ends().size()
	var shares := _deal(wave_queue(wave + 1, points.size()), points.size())
	for i in range(open_ends, points.size()):
		var count := 0
		for n in shares[i].size():
			var kind: EnemyKind = shares[i][n]
			if is_raider(n) and not (kind.guards_bosses or kind.stat(&"boss")):
				count += 1
		if count > 0:
			raiders[points[i]] = raiders.get(points[i], 0) + count
	return raiders


func _spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var road := road_builder.network
	if road == null:
		return points
	var grid := road_builder.map.grid
	for exit in spawning_ends():
		points.append(exit.node.edge(grid, exit.direction))
	for index in road.hostile_sites():
		var at := grid.axial_to_world(road.sites[index].anchor())
		at.y = grid.road_y(Vector2(at.x, at.z), grid.get_height(road.sites[index].anchor()))
		points.append(at)
	return points


func start_wave(site: MapSite = null) -> void:
	if not can_start_wave():
		return
	wave_starting.emit()
	var road := road_builder.network
	_routes.clear()
	for exit in spawning_ends():
		_routes.append(road.route_from_exit(exit))
	var open_ends := _routes.size()
	for index in road.hostile_sites():
		if site == null or index != site.index:
			_routes.append(road.route_from_site(index))
	_raid_routes.clear()
	var targets := raid_targets()
	if raider_every > 0 and not targets.is_empty():
		for i in _routes.size():
			_raid_routes.append(road.raid_route(_routes[i], targets)
					if i >= open_ends else null)
	_siege = site
	_garrison_to_spawn = 0
	_garrison_alive = 0
	_part_gold = 0.0
	_breaches = 0
	_message = ""
	if site != null:
		_siege_route = road.route_from_site(site.index)
		_garrison_to_spawn = site.garrison()
		_garrison_squads = _garrison_of(site)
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


func besiege() -> void:
	var site := besiegeable_site()
	if site != null:
		start_wave(site)


func _spawn_next() -> float:
	if _squad.is_empty():
		_next_squad()
	var order: SpawnOrder = _squad.pop_front()
	var enemy: Enemy
	if _squad_garrison:
		_garrison_to_spawn -= 1
		_garrison_alive += 1
		enemy = _spawn(order.kind.scene, _siege_route, _escort_pace(order))
	else:
		_to_spawn -= 1
		if order.raider:
			enemy = _spawn(raider_scene, _raid_routes[_squad_route])
		else:
			enemy = _spawn(order.kind.scene, _routes[_squad_route], _escort_pace(order))
	var wait := _squad_time
	if not _squad.is_empty():
		wait = minf(balance.squad_spacing_cells / maxf(enemy.speed, 0.01),
				balance.garrison_interval if _squad_garrison else balance.spawn_interval)
	_squad_time -= wait
	return wait


func _next_squad() -> void:
	_squad_garrison = _garrison_to_spawn > 0 and (_to_spawn == 0 or not _squad_garrison)
	if _squad_garrison:
		_squad = _garrison_squads.pop_front()
	else:
		while _route_squads[_next_route].is_empty():
			_next_route = (_next_route + 1) % _routes.size()
		_squad = _route_squads[_next_route].pop_front()
		_squad_route = _next_route
		_next_route = (_next_route + 1) % _routes.size()
	_squad_time = _squad.size() * (balance.garrison_interval if _squad_garrison else balance.spawn_interval)
	_squad_pace = _pace_of(_squad)


func _garrison_of(site: MapSite) -> Array[Array]:
	var orders: Array[SpawnOrder] = []
	for group in site.army():
		for i in group.count:
			orders.append(SpawnOrder.new(group.kind))
	return WaveSquads.form(orders, balance.squad_size)


func _pace_of(squad: Array) -> float:
	var pace := INF
	for order: SpawnOrder in squad:
		if order.kind.escort:
			continue
		pace = minf(pace, balance.stat_of(raider_scene if order.raider else order.kind.scene, &"speed"))
	return pace if pace < INF else 0.0


func _escort_pace(order: SpawnOrder) -> float:
	return minf(_squad_pace, order.kind.escort_top_speed) if order.kind.escort else 0.0


func _spawn(scene: PackedScene, way: RoadNetwork.Route, pace: float = 0.0) -> Enemy:
	var enemy := balance.make(scene) as Enemy
	enemy.garrison = way == _siege_route
	if pace > 0.0:
		enemy.speed = pace
	if way.raid_site >= 0:
		enemy.raid_site = way.raid_site
		enemy.raid_distance = way.raid_distance
		enemy.raided.connect(_on_enemy_raided)
	if enemy.garrison and garrison_setup.is_valid():
		garrison_setup.call(_siege, enemy)
	_add(enemy)
	if enemy.garrison:
		enemy.size_factor = 1.25
	var grid := road_builder.map.grid
	enemy.start(way.curve, HexGrid.SQRT3 * grid.hex_size, grid, way.climbs, way.decks)
	_counted(enemy)
	return enemy


func _add(enemy: Enemy) -> void:
	var is_defender := enemy.garrison and _siege != null
	var strength := _siege.garrison_toughness(wave) if is_defender else wave
	enemy.toughen(health_factor(strength))
	enemy.level = enemy_level(strength)
	enemy.reached_camp.connect(_on_enemy_reached_camp)
	enemy.died.connect(_on_enemy_died)
	enemy.cargo_dropped.connect(_release_cargo)
	_enemies.global_transform = road_builder.map.global_transform
	_enemies.add_child(enemy)


func _counted(enemy: Enemy) -> void:
	_alive += 1
	enemy_spawned.emit(enemy)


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
			if enemy.boss or _breaches >= breaches_to_break(_siege):
				_break_siege()
		_refresh_ui()
		return
	camp_health = maxi(camp_health - enemy.camp_damage, 0)
	_refresh_ui()
	if camp_health == 0 and running:
		_lose()


func _on_enemy_died(enemy: Enemy) -> void:
	_alive -= 1
	treasury.earn(_pay(enemy))
	if enemy.garrison:
		_garrison_alive -= 1
		if _siege != null and _garrison_to_spawn == 0 and _garrison_alive == 0:
			_win_siege()


func _pay(enemy: Enemy) -> int:
	_part_gold += enemy.bounty * pay_factor() * (balance.garrison_bounty if enemy.garrison else 1.0)
	var whole := floori(_part_gold + 0.0001)
	_part_gold -= whole
	return whole


func breaches_to_break(site: MapSite) -> int:
	return maxi(ceili(site.garrison() * siege_break), 1)


func _win_siege() -> void:
	var site := _siege
	_siege = null
	var road := road_builder.network
	road.capture(site.index)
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


func _break_siege() -> void:
	var site := _siege
	_siege = null
	_garrison_to_spawn = 0
	if _squad_garrison:
		_squad.clear()
	for node in _enemies.get_children():
		var enemy := node as Enemy
		if enemy != null and enemy.garrison and enemy.is_alive():
			enemy.turn_back()
			_alive -= 1
	_garrison_alive = 0
	_message = "The siege was broken."
	siege_broken.emit(site)
	_refresh_ui()


func add_message(text: String) -> void:
	_message = (_message + " " + text).strip_edges()
	_refresh_ui()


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


func is_raider(n: int) -> bool:
	return raider_every > 0 and (n + 1) % raider_every == 0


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
	treasury.earn(balance.wave_bonus + settlement_income())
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


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "WaveUI"
	add_child(layer)
	var box := Ui.row(layer)
	box.position = Vector2(16, 16)
	_start_button = Ui.button(box, "Start wave", func() -> void: start_wave())
	_besiege_button = Ui.button(box, "", besiege)
	_close_button = Ui.button(box, "", func() -> void:
		var exit := selected_end()
		if exit != null and is_closed(exit):
			reopen_end(exit)
		elif exit != null:
			close_end(exit))
	_status = Ui.label(box)


func _refresh_ui() -> void:
	_start_button.disabled = not can_start_wave()
	var target := besiegeable_site()
	_besiege_button.visible = target != null and not running
	if target != null:
		_besiege_button.text = "Besiege (garrison %d)" % target.garrison()
		_besiege_button.tooltip_text = "%s.\nAs tough as the enemies of wave %d." \
				% [target.describe_army(), target.garrison_toughness(wave + 1)]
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
