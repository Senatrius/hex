class_name TutorialStep
extends Resource
## One thing a Tutorial has the player do: what it says, what it marks on the
## map, and when it is done.

enum Goal {
	PLACE_CAMP,
	START_ROAD,
	## `amount` pieces of road, over the whole game.
	LAY_PIECES,
	## `amount` towers standing.
	BUILD_TOWERS,
	## `amount` waves cleared.
	CLEAR_WAVES,
	CONNECT_SETTLEMENT,
	## A tower of level `amount`.
	LEVEL_TOWER,
	CAPTURE_SETTLEMENT,
	CONNECT_CAPITAL,
	CAPTURE_CAPITAL,
}

enum Mark {
	NONE,
	## `hex`.
	HEX,
	## Where the road can start from the camp.
	ROAD_START,
	## Where the road can go on.
	OPEN_ENDS,
	SETTLEMENT,
	CAPITAL,
}

@export_multiline var text: String = ""
@export var goal: Goal = Goal.PLACE_CAMP
@export_range(1, 50) var amount: int = 1
@export var mark: Mark = Mark.NONE
## For Mark.HEX, in the map's columns and rows, as the painter shows them.
@export var cell := Vector2i.ZERO
