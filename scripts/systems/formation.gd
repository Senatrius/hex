class_name Formation
extends RefCounted
## A recipe completed on the map: which towers and cells it uses, and the tower
## that stands in for its core.

var recipe: FormationRecipe
## The tower on the core cell. Hidden and dormant while the formation stands.
var core: Tower
## The towers feeding the core, dormant while the formation stands.
var feeders: Array[Tower] = []
## Road and water cells the shape needs (a FormationSlot.Need each), to check
## the shape still holds.
var cells: Dictionary[Vector2i, int] = {}
## The tower that shoots for the whole formation, on the core cell.
var tower: Tower
var ribbons: Array[Ribbon] = []


## Every tower in the formation, core first.
func members() -> Array[Tower]:
	var all: Array[Tower] = [core]
	all.append_array(feeders)
	return all
