class_name Campaign
extends Resource
## The islands of the game, for the sea map, and what the player has to play
## them with. An island opens once the player has earned enough renown (see
## Island.renown_needed). Towers come with the islands: each brings some, and
## they are the player's everywhere once it is won. The rest of the renown's
## use is `unlocks`.

const PATH := "res://resources/campaign.tres"

@export var islands: Array[Island] = []
## Towers there are on every island from the start.
@export var starting_towers: Array[PackedScene] = []
## What renown buys. Anything not in here needs no buying.
@export var unlocks: Array[Unlock] = []


## The game's one campaign.
static func current() -> Campaign:
	return load(PATH)


static func is_open(island: Island) -> bool:
	return Settings.tries_everything() or Progress.total_renown() >= island.renown_needed


static func is_unlocked(unlock: Unlock) -> bool:
	return Settings.tries_everything() or Progress.has_bought(unlock)


## The renown there is to earn on all of them.
func full_renown() -> int:
	return islands.reduce(func(sum: int, island: Island) -> int:
		return sum + island.full_renown(), 0)


## The towers the player has everywhere.
func towers_owned() -> Array[PackedScene]:
	var towers := starting_towers.duplicate()
	for island in islands:
		if Settings.tries_everything() or Progress.has_won(island):
			towers.append_array(island.towers)
	return towers


## Every tower there is in the game.
func all_towers() -> Array[PackedScene]:
	var towers := starting_towers.duplicate()
	for island in islands:
		towers.append_array(island.towers)
	return towers


## The towers there are to build on `island`: its own can be tried there
## before it is won.
func towers_on(island: Island) -> Array[PackedScene]:
	var towers := towers_owned()
	for tower in island.towers:
		if not towers.has(tower):
			towers.append(tower)
	return towers


## The recipes, buildings and road works that still have to be bought.
func locked_items() -> Array[Resource]:
	var locked: Array[Resource] = []
	for unlock in unlocks:
		if not is_unlocked(unlock):
			locked.append(unlock.item)
	return locked


## Of the towers `unlock` needs, those the player doesn't have yet.
func towers_missing_for(unlock: Unlock) -> Array[PackedScene]:
	var owned := towers_owned()
	return unlock.needed_towers().filter(func(tower: PackedScene) -> bool: return not owned.has(tower))


## The island that brings `tower`, or null.
func island_with(tower: PackedScene) -> Island:
	for island in islands:
		if island.towers.has(tower):
			return island
	return null


## The name on a tower's scene.
static func tower_name(tower: PackedScene) -> String:
	return EnemyKind.stat_of(tower, &"display_name")
