class_name Island
extends Resource
## An island of the campaign: its name and what there is to achieve on it.
## One .tres per island in resources/islands/.

## Names it in save files: never change it once players have saves.
@export var id: StringName
@export var display_name: String = "Island"
## A line about it on the sea map, or empty.
@export var summary: String = ""
@export var map_data: HexMapData
## The highest level on it, for islands with real mountains. 0: the Map's
## (level_count).
@export_range(0, 60) var top_level: int = 0
## Its waves and how tough they are. None: those of the scene.
@export var waves: WaveProfile
## All other numbers on it: gold, prices, towers, enemies. None: the usual ones
## (GameBalance.PATH).
@export var balance: GameBalance
## None: plain and green, as the scenes are.
@export var look: IslandLook
## Its capital, where that isn't the Map's usual one (an easier one, say).
@export var capital: HexFeature
## The road cards there are on it. None: the usual ones.
@export var road_pieces: Array[RoadPiece] = []
## Walks the player through it.
@export var tutorial: Tutorial
## Volcanic smoke lies over it (see AshSmoke).
@export var has_smoke: bool = false
## What comes over it every few waves: a scene whose root extends IslandEvent.
@export var event: PackedScene
## What every settlement on it can build, besides what its kind can.
@export var buildings: Array[Building] = []
## The towers it brings: there to build on it, and on every other island once
## it is won.
@export var towers: Array[PackedScene] = []
## Renown the player must have earned, over all islands, before it opens. Keep
## it low enough that winning the islands before it is always enough.
@export_range(0, 500) var renown_needed: int = 0
## Where it lies on the sea map: 0 to 1 from left to right and top to bottom.
@export var sea_position := Vector2(0.5, 0.5)
## Each pays its renown once, and only when the island is won.
@export var goals: Array[IslandGoal] = []


## Has `map` build this island, its way. Before it is ready.
func set_up(map: MapGenerator) -> void:
	if map_data != null:
		map.map_data = map_data
	if capital != null:
		# A copy: the scene's own list is shared.
		map.features = map.features.duplicate()
		var usual := map.features.find_custom(func(feature: HexFeature) -> bool: return feature.capital)
		map.features[usual] = capital
	if top_level > 0:
		map.level_count = top_level
	if look != null:
		look.dress(map)


## Whether it is played until the camp falls, with nothing to win (see
## EndlessIsland).
func is_endless() -> bool:
	return false


## What its save keeps besides the game, for islands that aren't files.
func origin() -> Dictionary:
	return {}


## The renown there is to earn on it.
func full_renown() -> int:
	var sum := 0
	for goal in goals:
		sum += goal.renown
	return sum
