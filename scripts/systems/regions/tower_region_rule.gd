class_name TowerRegionRule
extends RegionRule
## Changes the stats of towers standing in the region, after their levels and
## upgrades (towers in a forest see less far: extra_reach -1).

@export var changes: Array[StatChange] = []
## Only towers with one of these display names ("Arrow tower"). Empty: all.
@export var only_towers: PackedStringArray = []


func affects(tower: Tower) -> bool:
	return only_towers.is_empty() or only_towers.has(tower.display_name)
