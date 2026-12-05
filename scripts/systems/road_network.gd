class_name RoadNetwork
extends RefCounted
## The road enemies walk: a tree of cells growing out from the camp. Every cell
## knows the cell before it (towards the camp) and the cells after it. Cells
## with nothing after them are the open ends: enemies spawn there, and new
## pieces are placed there. The road never branches yet, but junctions only
## need a cell with two cells after it.
##
## Pieces are laid as lists of turns (see RoadPiece.turns): each entry turns
## the road by that many 60 degree steps, clockwise seen from above (the order
## of HexGrid.DIRECTIONS), and steps into the next cell.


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
## Every cell in the order it was added, camp first.
var _history: Array[Vector2i] = []
## How many cells each addition added (the camp, the first cell, each piece),
## in order, so undo() takes back a whole piece.
var _additions: Array[int] = []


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
	_additions.append(1)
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
	_additions.append(1)
	return true


## Whether `end` is an open end pieces can be laid from.
func is_open_end(end: Vector2i) -> bool:
	return _cells.has(end) and end != camp and _cells[end].next.is_empty()


## The cells a piece with these turns would fill, laid from the open end
## `end`, in order (some may be off the map or taken).
func piece_cells(end: Vector2i, turns: Array[int]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hex := end
	var heading := _cells[end].heading
	for turn in turns:
		heading = posmod(heading + turn, 6)
		hex = grid.neighbour(hex, heading)
		cells.append(hex)
	return cells


## Whether a piece with these turns fits at `end`: every cell it fills is free
## land, and it doesn't cross itself.
func can_place(end: Vector2i, turns: Array[int]) -> bool:
	if not is_open_end(end) or turns.is_empty():
		return false
	var seen: Dictionary[Vector2i, bool] = {}
	for hex in piece_cells(end, turns):
		if not can_build_on(hex) or seen.has(hex):
			return false
		seen[hex] = true
	return true


## Lays a piece at an open end. Returns the cells it filled, or an empty array
## if it doesn't fit.
func place(end: Vector2i, turns: Array[int]) -> Array[Vector2i]:
	if not can_place(end, turns):
		return []
	var cells := piece_cells(end, turns)
	var previous := end
	for hex in cells:
		_add(hex, previous, direction_between(previous, hex))
		previous = hex
	_additions.append(cells.size())
	return cells


## How many additions (the camp, the first cell, then each piece) the road
## has been built from.
func addition_count() -> int:
	return _additions.size()


## Takes back the most recent addition: the last piece laid, or the first road
## cell, or the camp. Returns false when there is nothing to undo.
func undo() -> bool:
	if _additions.is_empty():
		return false
	for i in _additions.pop_back():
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
		var center := _flat_center(route[i])
		var level := grid.get_height(route[i])
		if i > 0:
			var previous := _flat_center(route[i - 1])
			var previous_level := grid.get_height(route[i - 1])
			var middle := (previous + center) * 0.5
			# Along the ground's bumps: a few points on each half.
			for step in range(1, RoadMesh.STEPS_PER_HALF + 1):
				_add_ground_point(curve, previous.lerp(middle, float(step) / RoadMesh.STEPS_PER_HALF),
						previous_level)
			if previous_level != level:
				_add_ground_point(curve, middle, level)
			for step in range(1, RoadMesh.STEPS_PER_HALF):
				_add_ground_point(curve, middle.lerp(center, float(step) / RoadMesh.STEPS_PER_HALF),
						level)
		_add_ground_point(curve, center, level)
	return curve


func _flat_center(hex: Vector2i) -> Vector2:
	var center := grid.axial_to_world(hex)
	return Vector2(center.x, center.z)


func _add_ground_point(curve: Curve3D, point: Vector2, level: int) -> void:
	curve.add_point(Vector3(point.x, grid.surface_y(point, level), point.y))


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
