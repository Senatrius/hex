class_name Difficulty
extends Resource
## How hard the player wants an island: it only multiplies numbers of the
## island's GameBalance, so towers and enemies stay what they are.

## Names it in save files: never change it once players have saves.
@export var id: StringName
@export var display_name: String = "Normal"
## A line about it, for the player.
@export var summary: String = ""
## On enemies' health, shields and healing.
@export_range(0.1, 5.0, 0.05) var enemy_health: float = 1.0
## On the gold for kills.
@export_range(0.1, 5.0, 0.05) var kill_gold: float = 1.0
@export_range(0.1, 5.0, 0.05) var starting_gold: float = 1.0
