class_name SlowedJumpMod
extends TowerMod
## Lightning jumping to a slowed enemy (sprayed, held) uses up none of the
## tower's jumps.


func is_free_jump(_tower: Tower, enemy: Enemy) -> bool:
	return enemy.is_slowed()
