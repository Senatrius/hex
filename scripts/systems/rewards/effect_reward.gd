class_name EffectReward
extends Reward
## Sets a RewardEffect running when taken: for rewards that act on the road,
## the settlements or the waves rather than on towers.

## A scene whose root extends RewardEffect.
@export var effect: PackedScene


func on_taken(system: RewardSystem) -> void:
	if effect != null:
		system.add_effect(effect.instantiate() as RewardEffect)
