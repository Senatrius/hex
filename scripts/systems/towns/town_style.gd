@tool
class_name TownStyle
extends Resource
## What a kind of town is built from (see TownPlan for where it all goes).
## House models face -Z, their footprint is their mesh's bounding box, and they
## share one scale.

## Mixed by their weights.
@export var houses: Array[SceneryModel] = []
## One of each per town, by the square if there's room (a chapel).
@export var sights: Array[SceneryModel] = []
## Small things and trees for the space in between.
@export var props: Array[SceneryModel] = []
## A piece of street, one unit long and wide, laid flat.
@export var street: SceneryModel
## The square's paving, a disc of radius 1.
@export var paving: SceneryModel
## Stands on the square, unless the town's kind has its own (MapSite.landmark).
## In world units, facing -Z.
@export var landmark: PackedScene
@export var wall: WallStyle

@export_group("Sizes")
## Of one unit of the houses and props, as a part of hex_size. Each differs by
## up to scale_variation from it.
@export_range(0.01, 1.0, 0.005) var house_scale: float = 0.19
@export_range(0.0, 0.5, 0.01) var scale_variation: float = 0.07
## The rest are parts of hex_size too.
@export_range(0.0, 1.0, 0.01) var square_radius: float = 0.5
@export_range(0.02, 0.5, 0.01) var street_width: float = 0.17
## Free ground round each house, and between houses and the wall.
@export_range(0.0, 0.5, 0.01) var house_gap: float = 0.05
@export_range(0.0, 0.5, 0.01) var wall_gap: float = 0.13
@export_group("Amounts")
@export_range(0, 30) var houses_per_hex: int = 8
@export_range(0, 30) var props_per_hex: int = 5


## Everything TownPlan places, in the order its items number them.
func models() -> Array[SceneryModel]:
	var all: Array[SceneryModel] = []
	all.append_array(houses)
	all.append_array(sights)
	all.append_array(props)
	for paved: SceneryModel in [street, paving]:
		if paved != null:
			all.append(paved)
	return all
