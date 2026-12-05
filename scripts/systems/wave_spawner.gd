class_name WaveSpawner
extends Node3D
## Sends waves of enemies down the road, from its open ends to the camp. Road
## building is locked while a wave runs. Also pays out what connected sites
## give: a treasure's gold once, when the road first reaches it, and every
## connected settlement's gold after each wave. The UI is a placeholder until
## there is a proper HUD.

signal wave_started(wave: int)
signal wave_finished(wave: int)
signal camp_destroyed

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


func _ready() -> void:
	_enemies = Node3D.new()
	_enemies.name = "Enemies"
	add_child(_enemies)
	_build_ui()
	road_builder.road_changed.connect(_refresh_ui)
	road_builder.road_changed.connect(_loot_treasures)
	_refresh_ui()


func _process(delta: float) -> void:
	if not running:
		return
	if _to_spawn > 0:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn()
			_spawn_timer += spawn_interval
	elif _alive == 0:
		_finish_wave()


func can_start_wave() -> bool:
	var road := road_builder.network
	return not running and camp_health > 0 and road != null and not road.open_exits().is_empty() \
			and road_builder.has_played_this_break()


## How many enemies wave `number` has with `ends` open ends: the base size,
## plus branch_penalty of it for every end past the first.
func wave_size(number: int, ends: int) -> int:
	var base := first_wave_size + (number - 1) * wave_size_growth
	return roundi(base * (1.0 + branch_penalty * maxi(ends - 1, 0)))


func start_wave() -> void:
	if not can_start_wave():
		return
	var road := road_builder.network
	_routes.clear()
	# One route per open end (a fork's cell has one per open exit), taken in
	# turn, so each end gets an equal share of the wave.
	for exit in road.open_exits():
		_routes.append(road.route_from(exit.cell))
	_next_route = 0
	wave += 1
	running = true
	_to_spawn = wave_size(wave, _routes.size())
	_spawn_timer = 0.0
	road_builder.building_enabled = false
	_refresh_ui()
	wave_started.emit(wave)


func _spawn() -> void:
	var enemy := enemy_scene.instantiate() as Enemy
	enemy.reached_camp.connect(_on_enemy_reached_camp)
	enemy.died.connect(_on_enemy_died)
	# Routes are in map space, so the enemies live there too.
	_enemies.global_transform = road_builder.map.global_transform
	_enemies.add_child(enemy)
	var grid := road_builder.map.grid
	var way := _routes[_next_route]
	enemy.start(way.curve, HexGrid.SQRT3 * grid.hex_size, grid, way.climbs)
	_next_route = (_next_route + 1) % _routes.size()
	_to_spawn -= 1
	_alive += 1


func _on_enemy_reached_camp(enemy: Enemy) -> void:
	_alive -= 1
	camp_health = maxi(camp_health - enemy.camp_damage, 0)
	_refresh_ui()
	if camp_health == 0 and running:
		_lose()


func _on_enemy_died(enemy: Enemy) -> void:
	_alive -= 1
	if treasury != null:
		treasury.earn(enemy.bounty)


## Gold the connected settlements pay after a wave.
func settlement_income() -> int:
	var income := 0
	var road := road_builder.network
	if road == null:
		return income
	for index in road.connected_sites():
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
	_start_button.pressed.connect(start_wave)
	box.add_child(_start_button)
	_status = Label.new()
	box.add_child(_status)


func _refresh_ui() -> void:
	_start_button.disabled = not can_start_wave()
	var state := ""
	if camp_health == 0:
		state = "  The camp has fallen."
	elif running:
		state = "  Wave in progress..."
	var income := settlement_income()
	if income > 0:
		state += "  Settlements +%d gold per wave" % income
	_status.text = "  Wave %d   Camp health %d%s" % [wave, camp_health, state]
