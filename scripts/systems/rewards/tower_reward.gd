class_name TowerReward
extends Reward

@export var mod: TowerMod
## The tower scenes it applies to (a formation's tower counts as its own kind,
## so list it too if it should get the mod).
@export var towers: Array[PackedScene] = []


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


func _towers_of(system: RewardSystem) -> Array[Tower]:
	var all: Array[Tower] = []
	all.assign(system.tower_builder.towers.values())
	for kind in system.tower_builder.kinds:
		all.append(kind.template)
	return all


func applies_to(tower: Tower) -> bool:
	for scene in towers:
		if scene != null and tower.scene_file_path == scene.resource_path:
			return true
	return false
