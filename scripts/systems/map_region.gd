class_name MapRegion
extends RefCounted
## One region on the map: touching hexes painted with the same region (a
## forest, a rock field). Found by MapGenerator, like MapSite. Regions are
## where region rules will act (towers in a forest, enemies in wetland); for
## now they decide how scenery is spread.

## Its number in MapGenerator.map_regions.
var index: int
## The painted region id (MapGenerator.regions[id - 1]).
var id: int
var definition: HexFeature
var cells: Array[Vector2i] = []


func size() -> int:
	return cells.size()


## The lowest cell (by row, then column): a stable way to refer to it.
func anchor() -> Vector2i:
	var best := cells[0]
	for cell in cells:
		if cell.y < best.y or (cell.y == best.y and cell.x < best.x):
			best = cell
	return best
