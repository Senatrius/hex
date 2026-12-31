class_name IslandScene
extends Node3D

const PATH := "res://scenes/main.tscn"
const SEA_MAP_PATH := "res://scenes/sea_map.tscn"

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
@export var dark: CaveDark
@export var life: IslandLife
@export var events: IslandEvents
@export var reward_system: RewardSystem
@export var tower_builder: TowerBuilder
@export var formation_system: FormationSystem
@export var road_works: RoadWorks
@export var tutorial_guide: TutorialGuide


static func play(tree: SceneTree, chosen: Island) -> void:
	last_played = chosen
	tree.change_scene_to_file(PATH)


static func leave(tree: SceneTree) -> void:
	tree.paused = false
	if last_played is BuiltIsland:
		MapBuilder.enter(tree)
	else:
		tree.change_scene_to_file(SEA_MAP_PATH)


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
	smoke.is_on = island.veil == Island.Hiding.SMOKE
	dark.is_on = island.veil == Island.Hiding.DARK
	events.event_scene = island.event
	reward_system.island_buildings = island.buildings
	_hand_out(Campaign.current())
	if island.look != null:
		_put_on(island.look)
		if not island.look.life.is_empty():
			life.kinds = island.look.life


func _ready() -> void:
	_draw_ahead()


func _draw_ahead() -> void:
	var cover := CanvasLayer.new()
	cover.layer = 100
	var sheet := ColorRect.new()
	sheet.color = Color(0.1, 0.2, 0.28)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(sheet)
	add_child(cover)
	var first := FirstDraw.of(get_viewport().get_camera_3d(), map.meshes(),
			FirstDraw.looks_of(_scenes_ahead()))
	for i in FirstDraw.FRAMES:
		await get_tree().process_frame
	first.queue_free()
	cover.queue_free()


func _scenes_ahead() -> Array[PackedScene]:
	var scenes := tower_builder.available.duplicate()
	scenes.append(wave_spawner.raider_scene)
	var waves := wave_spawner.profile
	if waves != null:
		for kind in waves.kinds + [waves.boss_kind, waves.guard_kind]:
			if kind != null:
				scenes.append(kind.scene)
	for pool in reward_system.settlement_pools:
		for building in pool.buildings:
			scenes.append(building.model)
	for building in island.buildings:
		scenes.append(building.model)
	for kind in road_works.kinds:
		scenes.append(kind.scene)
	for recipe in formation_system.recipes:
		scenes.append(recipe.link_scene)
	return scenes


func _balance(balance: GameBalance) -> void:
	var difficulty := balance.difficulty(_difficulty_id())
	run.difficulty = difficulty
	wave_spawner.balance = balance
	wave_spawner.difficulty = difficulty
	wave_spawner.camp_health = balance.camp_health
	wave_spawner.treasury.gold = roundi(balance.starting_gold * difficulty.starting_gold)
	road_builder.balance = balance
	tower_builder.balance = balance
	reward_system.balance = balance
	map.sites_changed.connect(func() -> void:
		for site in map.sites:
			site.income = balance.income_of(site.feature))


func _difficulty_id() -> StringName:
	if island.is_endless():
		return GameBalance.NORMAL
	var saved := IslandSave.saved_difficulty(island)
	return saved if not saved.is_empty() else Settings.difficulty()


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
