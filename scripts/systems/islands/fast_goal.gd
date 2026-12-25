class_name FastGoal
extends IslandGoal
## Win early.

@export_range(1, 200) var by_wave: int = 25


func title(_run: IslandRun) -> String:
	return "Win by wave %d" % by_wave


func progress(run: IslandRun) -> String:
	return "wave %d" % run.wave_spawner.wave


func is_met(run: IslandRun) -> bool:
	return run.wave_spawner.wave <= by_wave


func is_out_of_reach(run: IslandRun) -> bool:
	return not is_met(run)
