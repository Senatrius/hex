class_name Campaign
extends Resource

const PATH := "res://resources/campaign.tres"

@export var islands: Array[Island] = []
## Towers there are on every island from the start.
@export var starting_towers: Array[PackedScene] = []
## What renown buys. Anything not in here needs no buying.
@export var unlocks: Array[Unlock] = []


static func current() -> Campaign:
	return load(PATH)


static func is_open(island: Island) -> bool:
	return Settings.tries_everything() or Progress.total_renown() >= island.renown_needed


static func is_unlocked(unlock: Unlock) -> bool:
	return Settings.tries_everything() or Progress.has_bought(unlock)


func full_renown() -> int:
	return islands.reduce(func(sum: int, island: Island) -> int:
		return sum + island.full_renown(), 0)


func towers_owned() -> Array[PackedScene]:
	var towers := starting_towers.duplicate()
	for island in islands:
		if Settings.tries_everything() or Progress.has_won(island):
			towers.append_array(island.towers)
	return towers


func all_towers() -> Array[PackedScene]:
	var towers := starting_towers.duplicate()
	for island in islands:
		towers.append_array(island.towers)
	return towers


func towers_on(island: Island) -> Array[PackedScene]:
	var towers := towers_owned()
	for tower in island.towers:
		if not towers.has(tower):
			towers.append(tower)
	return towers


func locked_items() -> Array[Resource]:
	var locked: Array[Resource] = []
	for unlock in unlocks:
		if not is_unlocked(unlock):
			locked.append(unlock.item)
	return locked


func towers_missing_for(unlock: Unlock) -> Array[PackedScene]:
	var owned := towers_owned()
	return unlock.needed_towers().filter(func(tower: PackedScene) -> bool: return not owned.has(tower))


func island_with(tower: PackedScene) -> Island:
	for island in islands:
		if island.towers.has(tower):
			return island
	return null


static func tower_name(tower: PackedScene) -> String:
	return EnemyKind.stat_of(tower, &"display_name")
