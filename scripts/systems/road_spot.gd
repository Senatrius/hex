class_name RoadSpot
extends RefCounted

var hex: Vector2i
var level := 0
var deck := false
var deck_y := 0.0


func height(grid: HexGrid, point: Vector2) -> float:
	return deck_y if deck else grid.road_y(point, level)
