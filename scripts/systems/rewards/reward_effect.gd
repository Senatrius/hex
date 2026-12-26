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


## The settlements the player holds, without the capital.
func captured_towns() -> Array[MapSite]:
	var towns: Array[MapSite] = []
	var road := system.road_builder().network
	if road == null:
		return towns
	for index in system.wave_spawner.raid_targets():
		towns.append(road.sites[index])
	return towns


## Whether `hex` is within `reach` steps of one of them.
func is_near_town(hex: Vector2i, reach: int) -> bool:
	return captured_towns().any(func(town: MapSite) -> bool:
		return town.cells.any(func(cell: Vector2i) -> bool:
			return HexGrid.distance(cell, hex) <= reach))


## Every living enemy.
func enemies() -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			found.append(enemy)
	return found
