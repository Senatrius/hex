class_name TowerMod
extends Resource

func extra_targets() -> int:
	return 0


func on_shot_landed(_tower: Tower, _point: Vector3) -> void:
	pass


func damage_multiplier(_tower: Tower, _target: Enemy) -> float:
	return 1.0


func extra_flight_cells() -> float:
	return 0.0


func is_free_jump(_tower: Tower, _enemy: Enemy) -> bool:
	return false


func jump_gain() -> float:
	return 0.0


func on_lightning(_tower: Tower, _struck: Array[Enemy], _power: float) -> Array[Enemy]:
	return []


func boulder_gain() -> float:
	return 0.0


func rolls_on_cells() -> int:
	return 0
