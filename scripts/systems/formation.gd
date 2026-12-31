class_name Formation
extends RefCounted

var recipe: FormationRecipe
var core: Tower
var feeders: Array[Tower] = []
var cells: Dictionary[Vector2i, bool] = {}
var joints: Array[Array] = []
var effect: ComboEffect
var tally := TowerTally.new()


func _init() -> void:
	tally.level = Damage.ANY_LEVEL


func member(type: Variant) -> Tower:
	for tower in members():
		if is_instance_of(tower, type):
			return tower
	return null


func members_of(type: Variant) -> Array[Tower]:
	return members().filter(func(tower: Tower) -> bool: return is_instance_of(tower, type))


func members() -> Array[Tower]:
	var all: Array[Tower] = [core]
	all.append_array(feeders)
	return all


func middle() -> Vector3:
	var sum := Vector3.ZERO
	for tower in members():
		sum += tower.global_position
	return sum / members().size()


func is_same(other: Formation) -> bool:
	return recipe == other.recipe and has_cells(other.member_cells())


func member_cells() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for tower in members():
		hexes.append(tower.cell)
	hexes.sort()
	return hexes


func has_cells(hexes: Array[Vector2i]) -> bool:
	return member_cells() == hexes
