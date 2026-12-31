class_name RoadSpot
extends RefCounted

var hex: Vector2i
var level := 0
var deck := false
var deck_y := 0.0


func height(grid: HexGrid, point: Vector2) -> float:
	return deck_y if deck else grid.road_y(point, level)


func beyond(direction: int) -> RoadSpot:
	var spot := RoadSpot.new()
	spot.hex = hex + HexGrid.DIRECTIONS[direction]
	spot.level = level
	spot.deck = deck
	spot.deck_y = deck_y
	return spot


func edge(grid: HexGrid, direction: int) -> Vector3:
	var at := grid.axial_to_world(hex).lerp(
			grid.axial_to_world(hex + HexGrid.DIRECTIONS[direction]), 0.5)
	at.y = height(grid, Vector2(at.x, at.z))
	return at
