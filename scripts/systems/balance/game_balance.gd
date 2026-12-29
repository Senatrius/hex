class_name GameBalance
extends Resource
## All the numbers a game is balanced with, in one file: gold, prices, towers,
## enemies, how waves get harder, and the difficulties to choose from.
##
## Islands use PATH; one with a file of its own (Island.balance) uses that.
## Everything here counts over what the scenes say. Which enemies come when,
## and how tough one island is next to the others, is in its WaveProfile.

const PATH := "res://resources/balance/default.tres"
const NORMAL := &"normal"

@export var difficulties: Array[Difficulty] = []

@export_group("Gold")
@export var starting_gold: int = 30
## Gold for clearing a wave.
@export var wave_bonus: int = 20
## Gold after every wave for each settlement held, and for a capital.
@export var settlement_income: int = 3
@export var capital_income: int = 8
## Part of their bounty the troops of a besieged settlement pay.
@export_range(0.0, 1.0, 0.05) var garrison_bounty: float = 0.5
## Gold for a settlement's first building, its second, and so on. Its length is
## how many each can have.
@export var building_costs: Array[int] = [30, 60]
## Gold for throwing away a road card (each more in a break costs double).
@export var discard_cost: int = 3
## Gold the player gets for laying no road before a wave.
@export var skip_gold: int = 5
## Gold for tearing back a piece of road.
@export var tear_back_cost: int = 5

@export_group("Tower levels")
## The first level-up costs this share of the tower's price.
@export var level_cost_share: float = 0.8
## Each level-up after that costs this many times the one before.
@export var level_cost_growth: float = 1.25
## Past this level it is late_cost_growth instead.
@export_range(1, 100) var late_from: int = 10
@export var late_cost_growth: float = 1.5
## A level with an upgrade to pick costs this many times the plain price.
@export var milestone_cost_factor: float = 2.0

@export_group("Waves")
@export var camp_health: int = 20
## Wave w's enemies have 1 + health_growth x (w ^ health_power - 1) times the
## health they have below. Wave 1 is always 1.
@export_range(0.0, 1.0, 0.005) var health_growth: float = 0.32
## The bend of that climb: 1 is a straight line, more rises ever faster.
@export_range(1.0, 2.0, 0.01) var health_power: float = 1.25
## Towers below an enemy's level do less damage to it. Enemies are one level
## higher every this many waves (0: never), counted from the wave after that.
@export_range(0, 20) var level_every: int = 2
@export_range(0, 100) var level_after: int = 10
@export_range(0, 50) var top_enemy_level: int = 20
## Seconds per enemy of a wave, and of a garrison.
@export var spawn_interval: float = 0.5
@export var garrison_interval: float = 0.5
## Gap between the enemies of a squad, in cells.
@export var squad_spacing_cells: float = 0.2
## Squad size of garrisons and raiders (other enemies' is in their EnemyKind).
@export_range(1, 12) var squad_size: int = 7

@export_group("Units")
@export var towers: Array[TowerBalance] = []
@export var enemies: Array[EnemyBalance] = []
## What buildings do damage with.
@export var buildings: Array[UnitBalance] = []

var _by_scene: Dictionary[PackedScene, UnitBalance] = {}


## The one islands use unless they have their own.
static func usual() -> GameBalance:
	return load(PATH)


## The difficulty with that id; Normal if there is none.
func difficulty(id: StringName) -> Difficulty:
	var normal: Difficulty = null
	for each in difficulties:
		if each.id == id:
			return each
		if each.id == NORMAL:
			normal = each
	return normal if normal != null else Difficulty.new()


## A copy of `scene` with its numbers from here.
func make(scene: PackedScene) -> Node:
	var node := scene.instantiate()
	var unit := _unit(scene)
	if unit != null:
		unit.apply(node, self)
	return node


## The number `property` that copies of `scene` get.
func stat_of(scene: PackedScene, property: StringName) -> Variant:
	var unit := _unit(scene)
	if unit != null:
		var numbers := unit.stats()
		if numbers.has(property):
			return numbers[property]
	return EnemyKind.stat_of(scene, property)


## Gold after every wave for a site with `feature`.
func income_of(feature: HexFeature) -> int:
	if feature.reward == 0:
		return 0
	return capital_income if feature.capital else settlement_income


func _unit(scene: PackedScene) -> UnitBalance:
	if _by_scene.is_empty():
		for unit: UnitBalance in towers + enemies + buildings:
			_by_scene[unit.scene] = unit
	return _by_scene.get(scene)
