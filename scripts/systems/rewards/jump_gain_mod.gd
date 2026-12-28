class_name JumpGainMod
extends TowerMod
## Lightning gets stronger with every jump instead of weaker.

## Added to the share of the damage each jump keeps.
@export_range(0.0, 2.0, 0.05) var gain: float = 0.45


func jump_gain() -> float:
	return gain
