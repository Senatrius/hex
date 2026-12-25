class_name Formation
extends RefCounted
## A recipe completed on the map: which towers and cells it uses, and the tower
## that stands in for its core (MERGE) or the combo that links them (LINK).

var recipe: FormationRecipe
## The tower on the core cell. Hidden and dormant while a MERGE formation
## stands.
var core: Tower
## The other towers: feeding the core, dormant (MERGE), or linked to it (LINK).
var feeders: Array[Tower] = []
## Road and water cells the shape needs (a FormationSlot.Need each), to check
## the shape still holds.
var cells: Dictionary[Vector2i, int] = {}
## Pairs of road cells the road must run between (see FormationSlot.joined).
var joints: Array[Array] = []
## MERGE: the tower that shoots for the whole formation, on the core cell.
## Null for LINK.
var tower: Tower
## LINK: the combo joining the towers. Null for MERGE.
var effect: ComboEffect
var ribbons: Array[Ribbon] = []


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
