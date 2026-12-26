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
@export var recipe: MapRecipe
## See the same in Island.
@export_range(0, 60) var top_level: int = 0
@export var look: IslandLook
@export var has_smoke: bool = false
@export var event: PackedScene
@export var buildings: Array[Building] = []
