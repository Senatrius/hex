class_name SettlementsGoal
extends IslandGoal
## Capture settlements besides the capital.

## How many. 0: every one on the island.
@export_range(0, 50) var count: int = 0


func title(run: IslandRun) -> String:
	return "Capture every settlement" if count == 0 else "Capture %d settlements" % _wanted(run)


func progress(run: IslandRun) -> String:
	return "%d/%d" % [run.captured_settlements(), _wanted(run)]


func is_met(run: IslandRun) -> bool:
	return _wanted(run) > 0 and run.captured_settlements() >= _wanted(run)


func stays_open() -> bool:
	return true


func _wanted(run: IslandRun) -> int:
	var there := run.settlement_count()
	return there if count == 0 else mini(count, there)
