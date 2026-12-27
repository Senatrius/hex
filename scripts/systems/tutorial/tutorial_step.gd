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
	## Only to be read.
	READ,
	LAY_BRIDGE,
	LAY_LADDER,
	OPEN_CHEST,
	PLACE_ROAD_WORK,
	BUILD_BUILDING,
	WAKE_LANDMARK,
	FORM_RECIPE,
}

## When a tip comes up (Tutorial.by_cue).
enum Cue {
	ALWAYS,
	## Before wave `cue_amount`, or later.
	WAVE,
	## The road is about to run into water, up against a cliff, into dense
	## forest, or close by a chest or a sleeping landmark.
	WATER_AHEAD,
	CLIFF_AHEAD,
	FOREST_AHEAD,
	CHEST_NEAR,
	LANDMARK_NEAR,
	HOLDS_SETTLEMENT,
	CHEST_OPENED,
	## A tower of level `cue_amount` stands.
	TOWER_LEVEL,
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
	## The one nearest to the road.
	CHEST,
	LANDMARK,
}

@export_multiline var text: String = ""
@export var goal: Goal = Goal.PLACE_CAMP
@export_range(1, 50) var amount: int = 1
@export var mark: Mark = Mark.NONE
## For Mark.HEX, in the map's columns and rows, as the painter shows them.
@export var cell := Vector2i.ZERO
@export var cue: Cue = Cue.ALWAYS
@export_range(1, 100) var cue_amount: int = 1
## Its layout is drawn under the text.
@export var recipe: FormationRecipe
