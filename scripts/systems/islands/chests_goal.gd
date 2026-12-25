class_name ChestsGoal
extends IslandGoal
## Open treasure chests.

## How many. 0: every one on the island.
@export_range(0, 50) var count: int = 0


func title(run: IslandRun) -> String:
	return "Open every chest" if count == 0 else "Open %d chests" % _wanted(run)


func progress(run: IslandRun) -> String:
	return "%d/%d" % [run.opened_chests(), _wanted(run)]


func is_met(run: IslandRun) -> bool:
	return _wanted(run) > 0 and run.opened_chests() >= _wanted(run)


func stays_open() -> bool:
	return true


func _wanted(run: IslandRun) -> int:
	var there := run.landmark_system.chests().size()
	return there if count == 0 else mini(count, there)
