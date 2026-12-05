class_name MapSite
extends RefCounted
## A settlement or treasure on the map: hexes painted with the same site
## feature (see HexFeature.site) that touch each other. Found by MapGenerator.

## Its number in MapGenerator.sites.
var index: int
var feature: HexFeature
var cells: Array[Vector2i] = []


func kind() -> HexFeature.Site:
	return feature.site


func reward() -> int:
	return feature.reward


func is_settlement() -> bool:
	return feature.site == HexFeature.Site.SETTLEMENT


func is_treasure() -> bool:
	return feature.site == HexFeature.Site.TREASURE


func is_capital() -> bool:
	return is_settlement() and feature.capital


## Defenders that come out when it is besieged.
func garrison() -> int:
	return feature.garrison_per_cell * cells.size()


## A spot in the middle of it, in map-space X/Z.
func centre(grid: HexGrid) -> Vector3:
	var sum := Vector3.ZERO
	for hex in cells:
		sum += grid.axial_to_world(hex)
	return sum / cells.size()
