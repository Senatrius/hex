class_name TowerReward
extends Reward
## Gives a TowerMod to every tower of the listed kinds, those standing when it
## is switched on and those built while it is.

@export var mod: TowerMod
## The tower scenes it applies to (a formation's tower counts as its own kind,
## so list it too if it should get the mod).
@export var towers: Array[PackedScene] = []


## Only when one of its towers can be built (is in the tower builder's list).
## Formation towers alone don't count: they come from buildable ones.
func is_available(system: RewardSystem) -> bool:
	if system.tower_builder == null:
		return true
	for scene in towers:
		if scene != null and system.tower_builder.tower_scenes.any(
				func(buildable: PackedScene) -> bool: return buildable != null \
						and buildable.resource_path == scene.resource_path):
			return true
	return false


func on_started(system: RewardSystem) -> void:
	for tower in system.all_towers():
		on_tower_added(tower)


func on_stopped(system: RewardSystem) -> void:
	for tower in system.all_towers():
		if applies_to(tower):
			tower.remove_mod(mod)


func on_tower_added(tower: Tower) -> void:
	if mod != null and applies_to(tower):
		tower.add_mod(mod)


func applies_to(tower: Tower) -> bool:
	for scene in towers:
		if scene != null and tower.scene_file_path == scene.resource_path:
			return true
	return false
