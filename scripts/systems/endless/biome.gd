class_name Biome
extends Resource
## A kind of island the endless mode makes: the land's recipe, how it looks,
## and what is special about it. The campaign's islands of the same kind use
## the same look, event and buildings.

## Names it in save files: never change it once players have saves.
@export var id: StringName
@export var display_name: String = "Biome"
## A line about it, for the player.
@export var summary: String = ""
## None: it can't be made up, only painted.
@export var recipe: MapRecipe
## See the same in Island.
@export_range(0, 60) var top_level: int = 0
@export var look: IslandLook
@export var has_smoke: bool = false
@export var event: PackedScene
@export var buildings: Array[Building] = []
@export var road_pieces: Array[RoadPiece] = []
## Ground up to this level goes under water now and then (see HighTide). 0: none
## does.
@export_range(0, 5) var flooded_level: int = 0


## Makes `island` this kind of land.
func give_to(island: Island) -> void:
	island.top_level = top_level
	island.look = look
	island.has_smoke = has_smoke
	island.event = event
	island.buildings = buildings
	island.road_pieces = road_pieces
