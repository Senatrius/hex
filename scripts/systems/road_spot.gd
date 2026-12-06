class_name RoadSpot
extends RefCounted
## Where a piece of road is: a hex, on the ground at the hex's level, or on a
## bridge deck flat at `deck_y` (map space). RoadNetwork.Cell extends it; the
## road mesh, enemy routes and markers work from it (see RoadMesh).

var hex: Vector2i
## The ground's level, or the level a deck keeps.
var level := 0
var deck := false
var deck_y := 0.0


## The road's height at map-space X/Z `point` on this spot.
func height(grid: HexGrid, point: Vector2) -> float:
	return deck_y if deck else grid.road_y(point, level)
