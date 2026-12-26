class_name Island
extends Resource
## An island of the campaign: its name and what there is to achieve on it.
## One .tres per island in resources/islands/.

## Names it in save files: never change it once players have saves.
@export var id: StringName
@export var display_name: String = "Island"
## Each pays its renown once, and only when the island is won.
@export var goals: Array[IslandGoal] = []


## The renown there is to earn on it.
func full_renown() -> int:
	var sum := 0
	for goal in goals:
		sum += goal.renown
	return sum
