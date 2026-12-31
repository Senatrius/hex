class_name SlowedJumpMod
extends TowerMod

func is_free_jump(_tower: Tower, enemy: Enemy) -> bool:
	return enemy.is_slowed()
