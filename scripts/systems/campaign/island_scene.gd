class_name IslandScene
extends Node3D
## The scene an island is played in: sets it up for whichever island was
## chosen on the sea map, before anything else in it starts.

const PATH := "res://scenes/main.tscn"
const SEA_MAP_PATH := "res://scenes/sea_map.tscn"

## The island played last, or null: the sea map starts on it.
static var last_played: Island

## Played when the scene is run on its own from the editor.
@export var island: Island
@export var map: MapGenerator
@export var run: IslandRun
@export var wave_spawner: WaveSpawner
@export var road_builder: RoadBuilder
@export var sun: DirectionalLight3D
@export var sky: WorldEnvironment
@export var smoke: AshSmoke
@export var events: IslandEvents
@export var reward_system: RewardSystem
@export var tower_builder: TowerBuilder
@export var formation_system: FormationSystem
@export var road_works: RoadWorks
@export var tutorial_guide: TutorialGuide


## Leaves the current scene for `chosen`.
static func play(tree: SceneTree, chosen: Island) -> void:
	last_played = chosen
	tree.change_scene_to_file(PATH)


## Leaves the island for where the player came from: the map builder for a map
## tried out there, otherwise the sea map.
static func leave(tree: SceneTree) -> void:
	tree.paused = false
	if last_played is BuiltIsland:
		MapBuilder.enter(tree)
	else:
		tree.change_scene_to_file(SEA_MAP_PATH)


# Parents enter the tree before their children are ready.
func _enter_tree() -> void:
	if last_played != null:
		island = last_played
	run.island = island
	island.set_up(map)
	if island.waves != null:
		wave_spawner.profile = island.waves
	_balance(island.balance if island.balance != null else GameBalance.usual())
	if not island.road_pieces.is_empty():
		road_builder.pieces = island.road_pieces
	tutorial_guide.tutorial = island.tutorial
	smoke.is_on = island.has_smoke
	events.event_scene = island.event
	reward_system.island_buildings = island.buildings
	_hand_out(Campaign.current())
	if island.look != null:
		_put_on(island.look)


## Hands out the numbers of `balance`, on the difficulty the player chose.
func _balance(balance: GameBalance) -> void:
	var difficulty := balance.difficulty(_difficulty_id())
	run.difficulty = difficulty
	wave_spawner.balance = balance
	wave_spawner.difficulty = difficulty
	wave_spawner.camp_health = balance.camp_health
	wave_spawner.wave_bonus = balance.wave_bonus
	wave_spawner.garrison_bounty = balance.garrison_bounty
	wave_spawner.spawn_interval = balance.spawn_interval
	wave_spawner.garrison_interval = balance.garrison_interval
	wave_spawner.squad_spacing_cells = balance.squad_spacing_cells
	wave_spawner.squad_size = balance.squad_size
	wave_spawner.treasury.starting_gold = roundi(balance.starting_gold * difficulty.starting_gold)
	road_builder.discard_cost = balance.discard_cost
	road_builder.tear_back_cost = balance.tear_back_cost
	tower_builder.balance = balance
	reward_system.balance = balance
	tutorial_guide.settlement_growth.costs = balance.building_costs
	# First in line, so everyone else finds it set.
	map.sites_changed.connect(func() -> void:
		for site in map.sites:
			site.income = balance.income_of(site.feature))


## A game in progress keeps the difficulty it was started on. Endless games
## have only the one, so their records compare.
func _difficulty_id() -> StringName:
	if island.is_endless():
		return GameBalance.NORMAL
	var saved := IslandSave.saved_difficulty(island)
	return saved if not saved.is_empty() else Settings.difficulty()


## Leaves only what the player has: towers, and what was unlocked.
func _hand_out(campaign: Campaign) -> void:
	tower_builder.available = campaign.towers_on(island)
	var locked := campaign.locked_items()
	reward_system.locked_buildings = locked
	formation_system.recipes = formation_system.recipes.filter(
			func(recipe: FormationRecipe) -> bool: return not locked.has(recipe))
	road_works.kinds = road_works.kinds.filter(
			func(kind: RoadWorkKind) -> bool: return not locked.has(kind))


func _put_on(look: IslandLook) -> void:
	look.light(sun, sky)
	if look.road_style != null:
		road_builder.road_style = look.road_style
	if look.weather != null:
		add_child.call_deferred(look.weather.instantiate())
