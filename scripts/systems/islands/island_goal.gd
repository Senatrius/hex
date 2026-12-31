class_name IslandGoal
extends Resource

## Names it in save files: unique on its island, and never changed once players
## have saves.
@export var id: StringName
@export_range(0, 100) var renown: int = 1


func title(_run: IslandRun) -> String:
	return summary()


func summary() -> String:
	return ""


func progress(_run: IslandRun) -> String:
	return ""


func is_met(_run: IslandRun) -> bool:
	return false


func stays_open() -> bool:
	return false


func is_out_of_reach(_run: IslandRun) -> bool:
	return false
