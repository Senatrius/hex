class_name TowerReward
extends Reward
## Gives a TowerMod to every tower of the listed kinds, those standing when it
## is switched on and those built while it is.

@export var mod: TowerMod
## The tower scenes it applies to (a formation's tower counts as its own kind,
## so list it too if it should get the mod).
@export var towers: Array[PackedScene] = []


## Only when the player has one of its towers here.
## Formation towers alone don't count: they come from buildable ones.
func is_available(system: RewardSystem) -> bool:
	if system.tower_builder == null:
		return true
	return towers.any(system.tower_builder.is_available)


func helped_towers() -> Array[PackedScene]:
	return towers


func on_started(system: RewardSystem) -> void:
	for tower in _towers_of(system):
		on_tower_added(tower)


func on_stopped(system: RewardSystem) -> void:
	for tower in _towers_of(system):
		if applies_to(tower):
			tower.remove_mod(mod)


func on_tower_added(tower: Tower) -> void:
	if mod != null and applies_to(tower):
		tower.add_mod(mod)


## Those standing, and the ones the placing preview goes by.
func _towers_of(system: RewardSystem) -> Array[Tower]:
	var all := system.all_towers()
	if system.tower_builder != null:
		for kind in system.tower_builder.kinds:
			all.append(kind.template)
	return all


func applies_to(tower: Tower) -> bool:
	for scene in towers:
		if scene != null and tower.scene_file_path == scene.resource_path:
			return true
	return false
