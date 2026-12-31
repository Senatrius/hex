class_name Building
extends Resource

@export var display_name: String = "Building"
## What it does, for as long as its settlement isn't raided.
@export var reward: Reward
## Stands in the middle of its cell. Origin on the ground, made for a hex_size
## of 5, about 3 units wide at most.
@export var model: PackedScene
## White shape on its token on the strategy map.
@export var map_icon: Texture2D


func description() -> String:
	return reward.description if reward != null else ""
