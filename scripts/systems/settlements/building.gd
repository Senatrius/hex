class_name Building
extends Resource
## Something a captured settlement can add, such as a Forge's powder mill: a
## model standing on a new cell of the settlement, and what it does for the
## whole island (a Reward). What each kind of settlement can build is in its
## RewardPool.

@export var display_name: String = "Building"
## What it does, for as long as its settlement isn't raided.
@export var reward: Reward
## Stands in the middle of its cell. Origin on the ground, made for a hex_size
## of 5, about 3 units wide at most.
@export var model: PackedScene
## White shape on its token on the strategy map.
@export var map_icon: Texture2D


## Shown to the player before building.
func description() -> String:
	return reward.description if reward != null else ""
