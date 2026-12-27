class_name HighTide
extends IslandEvent
## The sea comes up over the lowest ground. Towers there are under water and
## don't shoot, and enemies on the road there wade slowly, which makes them easy
## prey for pontoons (see Enemy.is_over_water()). Pontoons ride the tide and
## reach further.
##
## Maps for it: whatever shouldn't flood is higher than `flood_level`.

const SOURCE := &"high_tide"
## Wading and being out are renewed all the time, and wear off after this.
const RENEW_SECONDS := 0.3

@export_category("Rule")
## Ground up to this level floods.
@export_range(1, 5) var flood_level: int = 1
## What wading enemies' speed is multiplied by.
@export_range(0.1, 1.0, 0.05) var wade_speed: float = 0.65
## Hexes pontoons reach further.
@export_range(0, 3) var pontoon_reach: int = 1

@export_category("Look")
## How deep the flooded ground lies, as a part of a level.
@export_range(0.1, 0.95, 0.05) var depth: float = 0.6
@export_range(0.1, 10.0, 0.1) var rise_seconds: float = 3.0

var _further: Array[StatChange] = []
var _nothing: Array[StatChange] = []
var _share := 0.0
## How far each pontoon has been lifted.
var _lifted: Dictionary[Tower, float] = {}


func _ready() -> void:
	var change := StatChange.new()
	change.property = &"extra_reach"
	change.op = StatChange.Op.ADD
	change.amount = pontoon_reach
	_further = [change]
	events.tower_builder.add_note_source(SOURCE, note_for)
	events.tower_builder.tower_sold.connect(func(tower: Tower) -> void: _lifted.erase(tower))


func _start(at_once: bool) -> void:
	events.tower_builder.add_changes_source(SOURCE, changes_at)
	if at_once:
		_share = 1.0


func _stop() -> void:
	events.tower_builder.remove_changes_source(SOURCE)


func changes_at(tower: Tower, _hex: Vector2i) -> Array[StatChange]:
	return _further if tower is PontoonTower else _nothing


## Whether the tide covers `hex`.
func floods(hex: Vector2i) -> bool:
	var grid := events.tower_builder.map.grid
	var level := grid.get_height(hex)
	return level > 0 and level <= flood_level


## For the placing hint and the selected tower's text. Not only when it is near:
## who builds down there should know.
func note_for(tower: Tower, hex: Vector2i) -> String:
	if tower is PontoonTower:
		return "High tide: reach +%d." % pontoon_reach if is_on or events.is_coming() else ""
	if tower.ground == Tower.Ground.WATER or not floods(hex):
		return ""
	return "Under water: it can't shoot until the tide goes out." if is_on \
			else "Sandbank: under water at high tide, and can't shoot then."


func _physics_process(_delta: float) -> void:
	if not is_on:
		return
	for tower: Tower in events.tower_builder.towers.values():
		if tower.ground != Tower.Ground.WATER and floods(tower.cell):
			tower.knock_out(RENEW_SECONDS)
	for enemy: Enemy in get_tree().get_nodes_in_group(Enemy.GROUP):
		if enemy.is_alive() and not enemy.on_deck() and floods(enemy.cell):
			enemy.wade(wade_speed, RENEW_SECONDS)


func _process(delta: float) -> void:
	var wanted := 1.0 if is_on else 0.0
	if _share == wanted and wanted == 0.0 and _lifted.is_empty():
		return
	_share = move_toward(_share, wanted, GameSpeed.real_seconds(delta) / rise_seconds)
	var builder := events.tower_builder
	var rise := builder.map.set_tide(smoothstep(0.0, 1.0, _share), flood_level, depth)
	for tower: Tower in builder.towers.values():
		if tower.ground == Tower.Ground.WATER:
			tower.position.y += rise - _lifted.get(tower, 0.0)
			_lifted[tower] = rise
	if _share == 0.0:
		_lifted.clear()
