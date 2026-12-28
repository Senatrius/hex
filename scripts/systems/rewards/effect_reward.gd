class_name EffectReward
extends Reward
## Sets a RewardEffect running: for rewards that act on the road, the
## settlements or the waves rather than on towers.

## A scene whose root extends RewardEffect.
@export var effect: PackedScene
## The towers it is for, to show the player. Empty: none in particular.
@export var helps: Array[PackedScene] = []


func helped_towers() -> Array[PackedScene]:
	return helps


func on_started(system: RewardSystem) -> void:
	if effect != null:
		system.start_effect(self, system.balance.make(effect) as RewardEffect)


func on_stopped(system: RewardSystem) -> void:
	system.stop_effect(self)
