class_name Reward
extends Resource
## Something a captured settlement offers, which lasts for the rest of the
## island. RewardSystem offers a few from the settlement's RewardPool and
## applies the one picked. Each kind of reward is a script extending this one;
## the rewards themselves are .tres files.

@export var display_name: String = "Reward"
## Shown on its button when offered.
@export_multiline var description: String = ""


## Whether it may be offered in this game, e.g. a tower reward only when
## one of its towers can be built.
func is_available(_system: RewardSystem) -> bool:
	return true


## Called once, when the player picks it. `system` gives access to the game
## (towers, road, waves).
func on_taken(_system: RewardSystem) -> void:
	pass


## Called for every tower built after it was taken, including formation
## towers.
func on_tower_added(_tower: Tower) -> void:
	pass
