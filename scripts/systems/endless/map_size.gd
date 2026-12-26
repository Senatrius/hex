class_name MapSize
extends Resource
## A size of island the endless mode makes.

## Names it in save files: never change it once players have saves.
@export var id: StringName
@export var display_name: String = "Medium"
## The map is this many hexes wide and high, sea included.
@export_range(32, 160) var hexes: int = 64
@export_range(1, 8) var capitals: int = 3
