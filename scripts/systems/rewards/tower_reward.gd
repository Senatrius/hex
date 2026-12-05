class_name TowerReward
extends Reward
## Gives a TowerMod to every tower of the listed kinds, those standing when it
## is taken and those built after.

@export var mod: TowerMod
## The tower scenes it applies to (a formation's tower counts as its own kind,
## so list it too if it should get the mod).
@export var towers: Array[PackedScene] = []


func on_taken(system: RewardSystem) -> void:
	for tower in system.all_towers():
		on_tower_added(tower)


func on_tower_added(tower: Tower) -> void:
	if mod != null and applies_to(tower):
		tower.add_mod(mod)


func applies_to(tower: Tower) -> bool:
	for scene in towers:
		if scene != null and tower.scene_file_path == scene.resource_path:
			return true
	return false
