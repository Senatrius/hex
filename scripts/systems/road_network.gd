class_name RoadNetwork
extends RefCounted
## The road enemies walk: a tree of cells growing out from the camp. Every cell
## knows the cell before it (towards the camp) and the cells after it. Cells
## with nothing after them are the open ends: enemies spawn there, and new
## pieces are placed there. The road never branches yet, but junctions only
## need a cell with two cells after it.

## A road piece fills one cell and sets how the road turns there.
enum Piece { STRAIGHT, GENTLE_LEFT, GENTLE_RIGHT, SHARP_LEFT, SHARP_RIGHT }

## How far each piece turns the road, in 60 degree steps. HexGrid.DIRECTIONS
## go clockwise as seen from above, so a left turn is a negative step.
const PIECE_TURNS: Dictionary[int, int] = {
	Piece.STRAIGHT: 0,
	Piece.GENTLE_LEFT: -1,
	Piece.GENTLE_RIGHT: 1,
	Piece.SHARP_LEFT: -2,
	Piece.SHARP_RIGHT: 2,
}


class Cell:
	var hex: Vector2i
	## The cell before this one, towards the camp. HexGrid.NO_HEX for the camp.
	var previous := HexGrid.NO_HEX
	## Direction (index into HexGrid.DIRECTIONS) the road travels from
	## `previous` into this cell. -1 for the camp.
	var heading := -1
	var next: Array[Vector2i] = []


var grid: HexGrid
var camp := HexGrid.NO_HEX
## Cells the road may not run through, such as towers.
var blocked: Dictionary[Vector2i, bool] = {}

var _cells: Dictionary[Vector2i, Cell] = {}
## Every cell in the order it was added, camp first, for undo().
var _history: Array[Vector2i] = []


func _init(p_grid: HexGrid) -> void:
	grid = p_grid


func has_camp() -> bool:
	return camp != HexGrid.NO_HEX


## True once the first road cell next to the camp is placed.
func has_road() -> bool:
	return has_camp() and not _cells[camp].next.is_empty()


func has_cell(hex: Vector2i) -> bool:
	return _cells.has(hex)


func get_cell(hex: Vector2i) -> Cell:
	return _cells.get(hex)


## Every road cell after the camp, in the order they were placed.
func road_cells() -> Array[Vector2i]:
	return _history.slice(1)


## Road cells with nothing after them: where enemies spawn and pieces go.
func open_ends() -> Array[Vector2i]:
	var ends: Array[Vector2i] = []
	for hex in road_cells():
		if _cells[hex].next.is_empty():
			ends.append(hex)
	return ends


## Whether a road may run through a hex. Water is off limits until bridges.
func can_build_on(hex: Vector2i) -> bool:
	return grid.has_hex(hex) and grid.get_height(hex) > 0 and not _cells.has(hex) \
			and not blocked.has(hex)


func set_camp(hex: Vector2i) -> bool:
	if has_camp() or not can_build_on(hex):
		return false
	camp = hex
	_add(hex, HexGrid.NO_HEX, -1)
	return true


## The first road cell, which also sets the direction the road leaves the
## camp in: any free land hex next to the camp.
func can_start_road(hex: Vector2i) -> bool:
	return has_camp() and not has_road() and direction_between(camp, hex) != -1 \
			and can_build_on(hex)


func start_road(hex: Vector2i) -> bool:
	if not can_start_road(hex):
		return false
	_add(hex, camp, direction_between(camp, hex))
	return true


## The hex a piece would fill if placed at the open end `end`.
func target_of(end: Vector2i, piece: Piece) -> Vector2i:
	var direction := posmod(_cells[end].heading + PIECE_TURNS[piece], 6)
	return grid.neighbour(end, direction)


func can_place(end: Vector2i, piece: Piece) -> bool:
	if not _cells.has(end) or end == camp or not _cells[end].next.is_empty():
		return false
	return can_build_on(target_of(end, piece))


## Places a piece at an open end. Returns the hex it fills, or HexGrid.NO_HEX
## if it cannot go there.
func place(end: Vector2i, piece: Piece) -> Vector2i:
	if not can_place(end, piece):
		return HexGrid.NO_HEX
	var hex := target_of(end, piece)
	_add(hex, end, direction_between(end, hex))
	return hex


## Removes the most recently added cell (the camp too, once it is the only
## one left). Returns false when there is nothing to undo.
func undo() -> bool:
	if _history.is_empty():
		return false
	var hex: Vector2i = _history.pop_back()
	var cell := _cells[hex]
	if cell.previous != HexGrid.NO_HEX:
		_cells[cell.previous].next.erase(hex)
	else:
		camp = HexGrid.NO_HEX
	_cells.erase(hex)
	return true


## The cells an enemy walks from `start` to the camp, both included.
func route_to_camp(start: Vector2i) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var hex := start
	while _cells.has(hex):
		route.append(hex)
		hex = _cells[hex].previous
	return route


## The path an enemy walks from `start` to the camp, as a curve in map space
## along the road's centre line on top of the terrain: from cell centre to
## cell centre, stepping straight up or down halfway between cells on
## different levels (the same line RoadMesh draws).
func route_curve(start: Vector2i) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.05 * grid.hex_size
	var route := route_to_camp(start)
	for i in route.size():
		var center := _surface_center(route[i])
		if i > 0:
			var previous := _surface_center(route[i - 1])
			var middle := (previous + center) * 0.5
			curve.add_point(Vector3(middle.x, previous.y, middle.z))
			if not is_equal_approx(previous.y, center.y):
				curve.add_point(Vector3(middle.x, center.y, middle.z))
		curve.add_point(center)
	return curve


func _surface_center(hex: Vector2i) -> Vector3:
	var center := grid.axial_to_world(hex)
	center.y = grid.level_to_y(grid.get_height(hex))
	return center


## The direction index from one hex to a neighbouring hex, or -1 if they are
## not neighbours.
static func direction_between(from: Vector2i, to: Vector2i) -> int:
	return HexGrid.DIRECTIONS.find(to - from)


func _add(hex: Vector2i, previous: Vector2i, heading: int) -> void:
	var cell := Cell.new()
	cell.hex = hex
	cell.previous = previous
	cell.heading = heading
	_cells[hex] = cell
	if previous != HexGrid.NO_HEX:
		_cells[previous].next.append(hex)
	_history.append(hex)
