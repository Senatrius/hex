class_name RewardPool
extends Resource
## A kind of settlement and what capturing it can offer, such as a Forge with
## tower upgrades. Shown on the settlement before it is besieged, so the player
## knows what kind of reward to expect, but not which one.

@export var display_name: String = "Settlement"
@export var rewards: Array[Reward] = []
