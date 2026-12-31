class_name Unlock
extends Resource

## Names it in save files: never change it once players have saves.
@export var id: StringName
## A FormationRecipe, a Building or a RoadWorkKind.
@export var item: Resource
## In renown.
@export_range(1, 50) var cost: int = 2


func title() -> String:
	return item.display_name


func description() -> String:
	return (item as Building).description() if item is Building else item.description


func group() -> String:
	if item is FormationRecipe:
		return "Recipes"
	return "Settlement buildings" if item is Building else "Road works"


func needed_towers() -> Array[PackedScene]:
	var needed: Array[PackedScene] = []
	if item is FormationRecipe:
		needed.append(item.core_scene)
		for slot: FormationSlot in item.slots:
			if slot.tower_scene != null and not needed.has(slot.tower_scene):
				needed.append(slot.tower_scene)
	elif item is Building and item.reward is TowerReward and item.reward.towers.size() == 1:
		needed.append(item.reward.towers[0])
	return needed
