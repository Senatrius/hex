class_name Reward
extends Resource

@export var display_name: String = "Reward"
## What it does, shown to the player.
@export_multiline var description: String = ""


func is_available(_system: RewardSystem) -> bool:
	return true


func helped_towers() -> Array[PackedScene]:
	return []


func on_started(_system: RewardSystem) -> void:
	pass


func on_stopped(_system: RewardSystem) -> void:
	pass


func on_tower_added(_tower: Tower) -> void:
	pass
