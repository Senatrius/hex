class_name Unlock
extends Resource
## Something the player buys with renown on the sea map, for good: a recipe, a
## settlement building or a road work. What no Unlock names is there from the
## start. No island may need one. One .tres each in resources/unlocks/, listed
## in the Campaign.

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


## The heading it goes under.
func group() -> String:
	if item is FormationRecipe:
		return "Recipes"
	return "Settlement buildings" if item is Building else "Road works"


## The towers it is no use without. A building that helps several kinds is
## fine with any of them, so it is only named when there is one.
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
