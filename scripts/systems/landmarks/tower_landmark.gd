class_name TowerLandmark
extends Landmark

@export var changes: Array[StatChange] = []
## The towers it helps, by display name ("Sniper"). Empty: all.
@export var only_towers: PackedStringArray = []


func affects(tower: Tower) -> bool:
	return only_towers.is_empty() or only_towers.has(tower.display_name)


func helps(tower: Tower) -> bool:
	return affects(tower) and tower.distance_to(hex) <= reach


func is_woken_by(_road: Array[Vector2i]) -> bool:
	return system.tower_builder.towers.values().any(helps)


func is_tempted_by(_planned: Array[Vector2i]) -> bool:
	var held := system.tower_builder.held_tower()
	return held != null and affects(held)


func tempt_text() -> String:
	return super() if helps(system.tower_builder.held_tower()) else summary


func hover_text() -> String:
	return summary if awake else summary + "\nAsleep: build one there to wake it."
