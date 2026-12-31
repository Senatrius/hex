class_name CapitalGoal
extends IslandGoal

func summary() -> String:
	return "Capture the capital"


func is_met(run: IslandRun) -> bool:
	return run.won
