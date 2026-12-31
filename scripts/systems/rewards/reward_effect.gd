class_name RewardEffect
extends Node3D

var system: RewardSystem


func stop() -> void:
	pass


func captured_towns() -> Array[MapSite]:
	var towns: Array[MapSite] = []
	var road := system.road_builder().network
	if road == null:
		return towns
	for index in system.wave_spawner.raid_targets():
		towns.append(road.sites[index])
	return towns


func is_near_town(hex: Vector2i, reach: int) -> bool:
	return captured_towns().any(func(town: MapSite) -> bool:
		return town.cells.any(func(cell: Vector2i) -> bool:
			return HexGrid.distance(cell, hex) <= reach))
