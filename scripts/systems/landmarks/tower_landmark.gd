class_name TowerLandmark
extends Landmark
## A landmark that makes some of the towers within `reach` hexes of it better
## (see LandmarkSystem.changes_for()).

@export var changes: Array[StatChange] = []
## The towers it helps, by display name ("Sniper"). Empty: all.
@export var only_towers: PackedStringArray = []


func affects(tower: Tower) -> bool:
	return only_towers.is_empty() or only_towers.has(tower.display_name)
