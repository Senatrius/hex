class_name IslandGoal
extends Resource
## Something to achieve on an island (see Island). Subclasses say what.

## Names it in save files: unique on its island, and never changed once players
## have saves.
@export var id: StringName
@export_range(0, 100) var renown: int = 1


## What to do, for the player.
func title(_run: IslandRun) -> String:
	return summary()


## The same where the island isn't being played (the sea map).
func summary() -> String:
	return ""


## How far along it is ("2/9"), or empty.
func progress(_run: IslandRun) -> String:
	return ""


func is_met(_run: IslandRun) -> bool:
	return false


## Whether it can still be met by playing on after the island is won.
## Otherwise it is judged the moment the capital falls.
func stays_open() -> bool:
	return false


## Whether it can't be met any more, though the game goes on.
func is_out_of_reach(_run: IslandRun) -> bool:
	return false
