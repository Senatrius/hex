class_name TutorialStep
extends Resource

enum Goal {
	PLACE_CAMP,
	START_ROAD,
	LAY_PIECES,
	BUILD_TOWERS,
	CLEAR_WAVES,
	CONNECT_SETTLEMENT,
	LEVEL_TOWER,
	CAPTURE_SETTLEMENT,
	CONNECT_CAPITAL,
	CAPTURE_CAPITAL,
	READ,
	LAY_BRIDGE,
	LAY_LADDER,
	OPEN_CHEST,
	PLACE_ROAD_WORK,
	BUILD_BUILDING,
	WAKE_LANDMARK,
	FORM_RECIPE,
}

enum Cue {
	ALWAYS,
	WAVE,
	WATER_AHEAD,
	CLIFF_AHEAD,
	FOREST_AHEAD,
	CHEST_NEAR,
	LANDMARK_NEAR,
	HOLDS_SETTLEMENT,
	CHEST_OPENED,
	TOWER_LEVEL,
}

enum Mark {
	NONE,
	HEX,
	ROAD_START,
	OPEN_ENDS,
	SETTLEMENT,
	CAPITAL,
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
