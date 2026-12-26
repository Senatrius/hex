class_name CapitalGoal
extends IslandGoal
## Capture the capital, which wins the island.


func summary() -> String:
	return "Capture the capital"


func is_met(run: IslandRun) -> bool:
	return run.won
