class_name Campaign
extends Resource
## The islands of the game, for the sea map. An island opens once the player
## has earned enough renown (see Island.renown_needed); it isn't spent.

@export var islands: Array[Island] = []


static func is_open(island: Island) -> bool:
	return Progress.total_renown() >= island.renown_needed


## The renown there is to earn on all of them.
func full_renown() -> int:
	return islands.reduce(func(sum: int, island: Island) -> int:
		return sum + island.full_renown(), 0)
