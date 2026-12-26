class_name CampHealthGoal
extends IslandGoal
## Win with enough of the camp's health left.

## The most health that may be lost.
@export_range(0, 100) var may_lose: int = 0


func title(run: IslandRun) -> String:
	if may_lose == 0:
		return summary()
	return "Win with %d camp health or more" % (run.full_camp_health - may_lose)


func summary() -> String:
	if may_lose == 0:
		return "Win with the camp unharmed"
	return "Win losing at most %d camp health" % may_lose


func progress(run: IslandRun) -> String:
	return "%d/%d" % [run.wave_spawner.camp_health, run.full_camp_health]


func is_met(run: IslandRun) -> bool:
	return run.wave_spawner.camp_health >= run.full_camp_health - may_lose


## Nothing heals the camp.
func is_out_of_reach(run: IslandRun) -> bool:
	return not is_met(run)
