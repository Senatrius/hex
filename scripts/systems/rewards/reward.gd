class_name Reward
extends Resource
## What a settlement's building does for the whole island (see Building).
## RewardSystem switches it on when the building goes up, and off and on again
## around raids. Each kind of reward is a script extending this one; the
## rewards themselves are .tres files. They are shared and hold no state.

@export var display_name: String = "Reward"
## What it does, shown to the player.
@export_multiline var description: String = ""


## Whether it does anything in this game, e.g. a tower reward only when one
## of its towers can be built.
func is_available(_system: RewardSystem) -> bool:
	return true


## The towers it is for, to show the player. Empty: none in particular.
func helped_towers() -> Array[PackedScene]:
	return []


## Called when it is switched on. `system` gives access to the game (towers,
## road, waves).
func on_started(_system: RewardSystem) -> void:
	pass


## Called when it is switched off: undo everything on_started() and
## on_tower_added() did.
func on_stopped(_system: RewardSystem) -> void:
	pass


## Called for every tower built while it is on, including formation towers.
func on_tower_added(_tower: Tower) -> void:
	pass
