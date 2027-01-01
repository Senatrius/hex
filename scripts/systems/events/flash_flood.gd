class_name FlashFlood
extends IslandEvent

const SOURCE := &"flash_flood"
const RENEW_SECONDS := 0.3
const FRONT_WIDTH := 1.5

@export_category("Rule")
## From the start of the wave until the water comes, in seconds.
@export_range(0.0, 60.0, 0.5) var comes_after: float = 14.0
## How fast the front runs down the riverbed, in hexes per second.
@export_range(0.5, 20.0, 0.5) var front_speed: float = 4.0
## Part of an enemy's full health the front takes, once.
@export_range(0.0, 1.0, 0.05) var health_share: float = 0.35
## How much of that a boss takes.
@export_range(0.0, 1.0, 0.05) var boss_share: float = 0.25
## What wading enemies' speed is multiplied by once the water is there.
@export_range(0.1, 1.0, 0.05) var wade_speed: float = 0.65

@export_category("Look")
@export_range(0.5, 10.0, 0.5) var sink_seconds: float = 3.0

var _along: Dictionary[Vector2i, float] = {}
var _front := -INF
var _length := 0.0
var _hit: Dictionary[int, bool] = {}
var _water: FloodWater
var _sunk := 1.0


func _ready() -> void:
	events.tower_builder.add_note_source(SOURCE, note_for)
	_water = FloodWater.new()
	add_child(_water)


func _start(at_once: bool) -> void:
	_along = _measure()
	_length = _along.values().max() if not _along.is_empty() else 0.0
	_front = _length + FRONT_WIDTH * 2.0 if at_once else -comes_after * front_speed
	_hit.clear()
	_sunk = 0.0
	_water.lay(_map(), _along)


func _stop() -> void:
	_hit.clear()


func is_flooded(hex: Vector2i) -> bool:
	return is_on and _along.has(hex) and _along[hex] <= _front


func note_for(tower: Tower, _hex: Vector2i) -> String:
	if tower.ground == Tower.Ground.WATER or not tower.hexes().any(_is_bed):
		return ""
	return "Under water: it can't shoot until the flood is over." if tower.hexes().any(is_flooded) \
			else "Riverbed: under water in a flash flood, and can't shoot then."


func _physics_process(delta: float) -> void:
	if not is_on or _along.is_empty():
		return
	_front = minf(_front + front_speed * delta, _length + FRONT_WIDTH * 2.0)
	for tower: Tower in events.tower_builder.towers.values():
		if tower.ground != Tower.Ground.WATER and tower.hexes().any(is_flooded):
			tower.knock_out(RENEW_SECONDS)
	for enemy in Enemy.all():
		if enemy.flying or enemy.on_deck() or not is_flooded(enemy.cell):
			continue
		enemy.wade(wade_speed, RENEW_SECONDS)
		if _front - _along[enemy.cell] <= FRONT_WIDTH and not _hit.has(enemy.get_instance_id()):
			_hit[enemy.get_instance_id()] = true
			enemy.take_damage(enemy.max_health * health_share * (boss_share if enemy.boss else 1.0),
					Damage.Type.NONE)


func _process(delta: float) -> void:
	if not is_on:
		_sunk = move_toward(_sunk, 1.0, GameSpeed.real_seconds(delta) / sink_seconds)
	_water.show_front(_front, smoothstep(0.0, 1.0, _sunk))


func _map() -> MapGenerator:
	return events.tower_builder.map


func _is_bed(hex: Vector2i) -> bool:
	return _map().grid.has_hex(hex) and _map().ground_at(hex) == HexFeature.Ground.RIVERBED


func _measure() -> Dictionary[Vector2i, float]:
	var grid := _map().grid
	var bed: Dictionary[Vector2i, bool] = {}
	for hex in grid.heights:
		if _is_bed(hex) and grid.get_height(hex) > 0:
			bed[hex] = true
	var to_mouth: Dictionary[Vector2i, int] = {}
	var ring: Array[Vector2i] = []
	for hex in bed:
		if HexGrid.DIRECTIONS.any(func(way: Vector2i) -> bool: return grid.is_water(hex + way)):
			ring.append(hex)
			to_mouth[hex] = 0
	if ring.is_empty() and not bed.is_empty():
		ring.append(bed.keys().reduce(func(low: Vector2i, hex: Vector2i) -> Vector2i:
			return hex if grid.get_height(hex) < grid.get_height(low) else low))
		to_mouth[ring[0]] = 0
	while not ring.is_empty():
		var next: Array[Vector2i] = []
		for hex in ring:
			for way in HexGrid.DIRECTIONS:
				if bed.has(hex + way) and not to_mouth.has(hex + way):
					to_mouth[hex + way] = to_mouth[hex] + 1
					next.append(hex + way)
		ring = next
	var along: Dictionary[Vector2i, float] = {}
	var longest: int = to_mouth.values().max() if not to_mouth.is_empty() else 0
	for hex in to_mouth:
		along[hex] = longest - to_mouth[hex]
	return along
