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
## RoadNetwork.capture()); capturing the capital wins the island.
##
## Also pays out what sites give: a treasure's gold once, when the road first
## reaches it, and every captured settlement's gold after each wave. The UI is
## a placeholder until there is a proper HUD.

signal wave_started(wave: int)
signal wave_finished(wave: int)
signal camp_destroyed
signal siege_won(site: MapSite)
signal siege_broken(site: MapSite)
## The capital was captured.
signal island_captured

@export var road_builder: RoadBuilder
## Pays out bounties and wave bonuses. Optional.
@export var treasury: Treasury
@export var enemy_scene: PackedScene = preload("res://scenes/enemy.tscn")
@export var camp_health: int = 20

@export_category("Waves")
@export var first_wave_size: int = 5
## Extra enemies in every wave after the first.
@export var wave_size_growth: int = 2
## Seconds between two enemies of a wave.
@export var spawn_interval: float = 1.0
## Extra enemies for every open end past the first, as a part of the wave:
## with p = 0.2 a wave of 30 over 2 ends is 36, 18 from each. Branching
## spreads enemies out but brings more of them.
@export_range(0.0, 1.0, 0.01) var branch_penalty: float = 0.2
## Gold for clearing a wave.
@export var wave_bonus: int = 5
## Part of a garrison that must get through to the camp to break the siege.
@export_range(0.05, 1.0, 0.01) var siege_break: float = 0.3

## The current (or last finished) wave; 0 before the first.
var wave := 0
var running := false

var _to_spawn := 0
var _spawn_timer := 0.0
var _alive := 0
## One route per open end of the road; spawns take turns between them.
var _routes: Array[RoadNetwork.Route] = []
var _next_route := 0
var _enemies: Node3D
var _status: Label
var _start_button: Button
## Treasures already paid out (site indices), so taking the road back and
## connecting again pays nothing.
var _looted: Dictionary[int, bool] = {}
## The settlement being besieged, or null.
var _siege: MapSite
var _siege_route: RoadNetwork.Route
var _garrison_to_spawn := 0
var _garrison_alive := 0
## Garrison enemies that got through to the camp this siege.
var _breaches := 0
var _spawn_count := 0
var _besiege_button: Button
var _message := ""


func _ready() -> void:
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_build_ui()
	road_builder.road_changed.connect(_refresh_ui)
	road_builder.road_changed.connect(_loot_treasures)
	road_builder.selector.hex_selected.connect(func(_hex: Vector2i) -> void: _refresh_ui())
	road_builder.selector.selection_cleared.connect(_refresh_ui)
	_refresh_ui()


func _process(delta: float) -> void:
	if not running:
		return
	if _to_spawn > 0 or _garrison_to_spawn > 0:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_next()
			_spawn_timer += spawn_interval
	elif _alive == 0:
		_finish_wave()


func can_start_wave() -> bool:
	var road := road_builder.network
	return not running and camp_health > 0 and road != null and road.spawn_point_count() > 0 \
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
	var base := first_wave_size + (number - 1) * wave_size_growth
	return roundi(base * (1.0 + branch_penalty * maxi(ends - 1, 0)))


## How many enemies the next wave sends from each spawn point (an open end's
## cell, or a hostile settlement's anchor cell), without any siege garrison.
## The same split start_wave() makes: routes taken in turn.
func forecast() -> Dictionary[Vector2i, int]:
	var counts: Dictionary[Vector2i, int] = {}
	var road := road_builder.network
	if road == null:
		return counts
	var points: Array[Vector2i] = []
	for exit in road.open_exits():
		points.append(exit.cell)
	for index in road.hostile_sites():
		points.append(road.sites[index].anchor())
	if points.is_empty():
		return counts
	var total := wave_size(wave + 1, points.size())
	for i in points.size():
		@warning_ignore("integer_division")
		var share := total / points.size() + (1 if i < total % points.size() else 0)
		counts[points[i]] = counts.get(points[i], 0) + share
	return counts


## Starts the next wave, with `site`'s garrison coming out of it as well (a
## siege) if one is given.
func start_wave(site: MapSite = null) -> void:
	if not can_start_wave():
		return
	var road := road_builder.network
	_routes.clear()
	# One route per open end (a fork's cell has one per open exit) and hostile
	# settlement, taken in turn, so each gets an equal share of the wave. A
	# besieged settlement sends its garrison instead.
	for exit in road.open_exits():
		_routes.append(road.route_from(exit.cell))
	for index in road.hostile_sites():
		if site == null or index != site.index:
			_routes.append(road.route_from_site(index))
	_siege = site
	_garrison_to_spawn = 0
	_garrison_alive = 0
	_breaches = 0
	_spawn_count = 0
	_message = ""
	if site != null:
		_siege_route = road.route_from_site(site.index)
		_garrison_to_spawn = site.garrison()
	_next_route = 0
	wave += 1
	running = true
	_to_spawn = wave_size(wave, _routes.size()) if not _routes.is_empty() else 0
	_spawn_timer = 0.0
	road_builder.building_enabled = false
	_refresh_ui()
	wave_started.emit(wave)


## Besieges the selected hostile settlement (see besiegeable_site()).
func besiege() -> void:
	var site := besiegeable_site()
	if site != null:
		start_wave(site)


## Spawns the next enemy: garrison and wave take turns while both have some.
func _spawn_next() -> void:
	_spawn_count += 1
	var garrison_turn := _garrison_to_spawn > 0 and (_to_spawn == 0 or _spawn_count % 2 == 0)
	if garrison_turn:
		_garrison_to_spawn -= 1
		_garrison_alive += 1
		_spawn(_siege_route, true)
	else:
		_to_spawn -= 1
		_spawn(_routes[_next_route], false)
		_next_route = (_next_route + 1) % _routes.size()


func _spawn(way: RoadNetwork.Route, garrison: bool) -> void:
	var enemy := enemy_scene.instantiate() as Enemy
	enemy.garrison = garrison
	enemy.reached_camp.connect(_on_enemy_reached_camp)
	enemy.died.connect(_on_enemy_died)
	# Routes are in map space, so the enemies live there too.
	_enemies.global_transform = road_builder.map.global_transform
	_enemies.add_child(enemy)
	if garrison:
		# Garrison troops are a little bigger, so they stand out.
		enemy.scale = Vector3.ONE * 1.25
	var grid := road_builder.map.grid
	enemy.start(way.curve, HexGrid.SQRT3 * grid.hex_size, grid, way.climbs)
	_alive += 1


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
		treasury.earn(enemy.bounty)
	if enemy.garrison:
		_garrison_alive -= 1
		if _siege != null and _garrison_to_spawn == 0 and _garrison_alive == 0:
			_win_siege()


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
	_message = "Captured %s!" % ("the capital" if site.is_capital() else "a settlement")
	road_builder.refresh()
	siege_won.emit(site)
	if site.is_capital():
		_message = "The capital is yours: island captured!"
		island_captured.emit()
	_refresh_ui()


## Too much of the garrison got through: the rest go back inside, and the
## settlement stays hostile (at full strength next time).
func _break_siege() -> void:
	var site := _siege
	_siege = null
	_garrison_to_spawn = 0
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


## Gold the captured settlements pay after a wave.
func settlement_income() -> int:
	var income := 0
	var road := road_builder.network
	if road == null:
		return income
	for index in road.captured:
		var site := road_builder.map.sites[index] if index < road_builder.map.sites.size() else null
		if site != null and site.is_settlement():
			income += site.reward()
	return income


## Pays out every newly connected treasure.
func _loot_treasures() -> void:
	var road := road_builder.network
	if road == null or treasury == null:
		return
	for index in road.connected_sites():
		if _looted.has(index) or index >= road_builder.map.sites.size():
			continue
		var site := road_builder.map.sites[index]
		if site.is_treasure():
			_looted[index] = true
			treasury.earn(site.reward())


func _finish_wave() -> void:
	running = false
	_siege = null
	if treasury != null:
		treasury.earn(wave_bonus + settlement_income())
	road_builder.building_enabled = true
	_refresh_ui()
	wave_finished.emit(wave)


func _lose() -> void:
	running = false
	_to_spawn = 0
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
	_status = Label.new()
	box.add_child(_status)


func _refresh_ui() -> void:
	_start_button.disabled = not can_start_wave()
	var target := besiegeable_site()
	_besiege_button.visible = target != null and not running
	if target != null:
		_besiege_button.text = "Besiege (garrison %d)" % target.garrison()
		_besiege_button.disabled = not can_start_wave()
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
