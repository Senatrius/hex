class_name EffectReward
extends Reward
## Sets a RewardEffect running: for rewards that act on the road, the
## settlements or the waves rather than on towers.

## A scene whose root extends RewardEffect.
@export var effect: PackedScene


func on_started(system: RewardSystem) -> void:
	if effect != null:
		system.start_effect(self, effect.instantiate() as RewardEffect)


func on_stopped(system: RewardSystem) -> void:
	system.stop_effect(self)
