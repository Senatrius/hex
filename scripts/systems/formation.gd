class_name Formation
extends RefCounted
## A recipe completed on the map: which towers and cells it uses, and the combo
## that joins them.

var recipe: FormationRecipe
## The tower on the core cell.
var core: Tower
## The other towers.
var feeders: Array[Tower] = []
## Road and water cells the shape needs (a FormationSlot.Need each), to check
## the shape still holds.
var cells: Dictionary[Vector2i, int] = {}
## Pairs of road cells the road must run between (see FormationSlot.joined).
var joints: Array[Array] = []
## What they do together. Null while the shape is only an offer.
var effect: ComboEffect
## What the combo itself has done, apart from its towers.
var tally := TowerTally.new()


func _init() -> void:
	# Combos hurt enemies of any level in full.
	tally.level = Damage.ANY_LEVEL


## The first member of type `type` (a tower class such as FlameTower), or null.
func member(type: Variant) -> Tower:
	for tower in members():
		if is_instance_of(tower, type):
			return tower
	return null


## Every member of type `type`, core first.
func members_of(type: Variant) -> Array[Tower]:
	return members().filter(func(tower: Tower) -> bool: return is_instance_of(tower, type))


## Every tower in the formation, core first.
func members() -> Array[Tower]:
	var all: Array[Tower] = [core]
	all.append_array(feeders)
	return all


## The point in the middle of all its towers.
func middle() -> Vector3:
	var sum := Vector3.ZERO
	for tower in members():
		sum += tower.global_position
	return sum / members().size()


## Whether `other` is the same recipe with the same towers.
func is_same(other: Formation) -> bool:
	return recipe == other.recipe and has_cells(other.member_cells())


func member_cells() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for tower in members():
		hexes.append(tower.cell)
	hexes.sort()
	return hexes


## Whether its towers stand on exactly `hexes` (sorted).
func has_cells(hexes: Array[Vector2i]) -> bool:
	return member_cells() == hexes
