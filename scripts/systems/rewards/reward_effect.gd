class_name RewardEffect
extends Node3D
## Something a reward sets running for as long as it is on, such as spikes on
## the road or archers on captured walls (see EffectReward). Each kind is a
## scene whose root extends this script, configured with exports there.
## RewardSystem adds it as its child and sets `system` first, so _ready() can
## reach the game through it, and frees it when the reward is switched off.

var system: RewardSystem


## Called just before it is freed: undo whatever it changed outside itself.
func stop() -> void:
	pass
