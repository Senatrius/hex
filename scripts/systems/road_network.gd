class_name RoadNetwork
extends RefCounted
## The road enemies walk: a tree of cells growing out from the camp. Every cell
## knows the cell before it (towards the camp), the cells after it, and the
## directions it leaves in (its exits; a fork has more than one). An exit
## nothing is built onto is an open end: enemies spawn at its cell, and the
## next piece goes onto the cell it points at. An exit pointing into a site (a
## settlement or treasure) connects that site instead: it is closed, and no
## enemies spawn there. The last open end can't be closed.
##
## Pieces are laid as lists of turns (see RoadPiece.turns): each cell's exit
## turns the road by that many 60 degree steps, clockwise seen from above (the
## order of HexGrid.DIRECTIONS). Only ladders may step up or down a cliff
## (HexGrid.is_cliff()).


## The way an enemy walks from an open end to the camp.
class Route:
	## The path, in map space, along the road's centre line on the terrain.
	var curve: Curve3D
	## Stretches of it that climb a ladder, as (from, to) distances along the
	## curve.
	var climbs := PackedVector2Array()


class Cell:
	var hex: Vector2i
	## The cell before this one, towards the camp. HexGrid.NO_HEX for the camp.
	var previous := HexGrid.NO_HEX
	## Direction (index into HexGrid.DIRECTIONS) the road travels from
	## `previous` into this cell. -1 for the camp.
	var heading := -1
	## Directions the road leaves this cell in: one, or more at a fork.
	var exits: Array[int] = []
	var next: Array[Vector2i] = []


## A way out of a road cell that nothing is built onto yet: an open end.
## Enemies spawn at its cell, and the next piece goes on its target.
class Exit:
	var cell: Vector2i
	## Index into HexGrid.DIRECTIONS.
	var direction: int
	## The cell a piece laid here starts on.
	var target: Vector2i

	func _init(p_cell: Vector2i, p_direction: int) -> void:
		cell = p_cell
		direction = p_direction
		target = p_cell + HexGrid.DIRECTIONS[p_direction]


var grid: HexGrid
var camp := HexGrid.NO_HEX
## Cells the road may not run through, such as towers.
var blocked: Dictionary[Vector2i, bool] = {}
## Site cells (settlements, treasures), each with its site's index (see
## MapGenerator.site_cells). The road can't run through them; exits pointing
## into them connect the site.
var site_cells: Dictionary[Vector2i, int] = {}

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


## Every exit nothing is built onto yet, in the order their cells were placed.
## A fork's cell can have several.
func open_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for hex in road_cells():
		var cell := _cells[hex]
		for direction in cell.exits:
			var target := hex + HexGrid.DIRECTIONS[direction]
			if not cell.next.has(target) and not site_cells.has(target):
				exits.append(Exit.new(hex, direction))
	return exits


## Every exit that points into a site: the road's connections to them.
func site_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for hex in road_cells():
		for direction in _cells[hex].exits:
			if site_cells.has(hex + HexGrid.DIRECTIONS[direction]):
				exits.append(Exit.new(hex, direction))
	return exits


## The sites the road connects to (indices, see site_cells), each once.
func connected_sites() -> Array[int]:
	var connected: Array[int] = []
	for hex in road_cells():
		for direction in _cells[hex].exits:
			var site: int = site_cells.get(hex + HexGrid.DIRECTIONS[direction], -1)
			if site >= 0 and not connected.has(site):
				connected.append(site)
	return connected


## The open exit whose target is `hex`, or null.
func exit_onto(hex: Vector2i) -> Exit:
	for exit in open_exits():
		if exit.target == hex:
			return exit
	return null


## Whether a road may run through a hex. Water is off limits until bridges.
func can_build_on(hex: Vector2i) -> bool:
	return grid.has_hex(hex) and grid.get_height(hex) > 0 and not _cells.has(hex) \
			and not blocked.has(hex) and not site_cells.has(hex)


func set_camp(hex: Vector2i) -> bool:
	if has_camp() or not can_build_on(hex):
		return false
	camp = hex
	var no_exits: Array[int] = []
	_add(hex, HexGrid.NO_HEX, -1, no_exits)
	_additions.append(1)
	return true


## The first road cell, which also sets the direction the road leaves the
## camp in: any free land hex next to the camp. It leaves straight on.
func can_start_road(hex: Vector2i) -> bool:
	return has_camp() and not has_road() and direction_between(camp, hex) != -1 \
			and can_build_on(hex) and not grid.is_cliff(camp, hex)


func start_road(hex: Vector2i) -> bool:
	if not can_start_road(hex):
		return false
	var heading := direction_between(camp, hex)
	var straight_on: Array[int] = [heading]
	_add(hex, camp, heading, straight_on)
	_additions.append(1)
	return true


## The cells a piece with these turns would fill, laid onto `exit`, in order
## (some may be off the map or taken): the first on the exit's target, each
## next one where the one before leaves to.
func piece_cells(exit: Exit, turns: Array[int]) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hex := exit.target
	var heading := exit.direction
	for turn in turns:
		cells.append(hex)
		heading = posmod(heading + turn, 6)
		hex = grid.neighbour(hex, heading)
	return cells


## The directions a piece laid onto `exit` leaves its last cell in.
func piece_exits(exit: Exit, way: RoadPiece.Way) -> Array[int]:
	var heading := exit.direction
	for turn in way.turns.slice(0, -1):
		heading = posmod(heading + turn, 6)
	var directions: Array[int] = [posmod(heading + way.turns[-1], 6)]
	for branch in way.branches:
		directions.append(posmod(heading + branch, 6))
	return directions


## Whether a piece played this way fits onto `exit`: the exit is open, every
## cell it fills is free land, it doesn't cross itself, it only steps up or
## down cliffs if it is a ladder (`crosses_cliffs`), and it doesn't close the
## road's last open end (see closes_last_end()).
func can_place(exit: Exit, way: RoadPiece.Way, crosses_cliffs: bool = false) -> bool:
	if exit == null or way.turns.is_empty() or not _is_open(exit):
		return false
	if closes_last_end(exit, way):
		return false
	var seen: Dictionary[Vector2i, bool] = {}
	var previous := exit.cell
	for hex in piece_cells(exit, way.turns):
		if not can_build_on(hex) or seen.has(hex):
			return false
		if not crosses_cliffs and grid.is_cliff(previous, hex):
			return false
		seen[hex] = true
		previous = hex
	return true


## Whether laying a piece this way onto `exit` would leave the road with no
## open end: every exit it adds points into a site, and `exit` was the last
## one. Then no enemies could spawn, so it isn't allowed.
func closes_last_end(exit: Exit, way: RoadPiece.Way) -> bool:
	if open_exits().size() > 1:
		return false
	var cells := piece_cells(exit, way.turns)
	for direction in piece_exits(exit, way):
		if not site_cells.has(cells[-1] + HexGrid.DIRECTIONS[direction]):
			return false
	return true


## Lays a piece onto an open exit. Returns the cells it filled, or an empty
## array if it doesn't fit.
func place(exit: Exit, way: RoadPiece.Way, crosses_cliffs: bool = false) -> Array[Vector2i]:
	if not can_place(exit, way, crosses_cliffs):
		return []
	var cells := piece_cells(exit, way.turns)
	var previous := exit.cell
	var heading := exit.direction
	for i in cells.size():
		var leaves: Array[int] = [posmod(heading + way.turns[i], 6)]
		if i == cells.size() - 1:
			leaves = piece_exits(exit, way)
		_add(cells[i], previous, heading, leaves)
		previous = cells[i]
		heading = leaves[0]
	_additions.append(cells.size())
	return cells


## How many additions (the camp, the first cell, then each piece) the road
## has been built from.
func addition_count() -> int:
	return _additions.size()


func _is_open(exit: Exit) -> bool:
	var cell: Cell = _cells.get(exit.cell)
	return cell != null and exit.cell != camp and cell.exits.has(exit.direction) \
			and not cell.next.has(exit.target) and not site_cells.has(exit.target)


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


## The way an enemy walks from `start` to the camp: along the road's centre
## line on the terrain, the same line RoadMesh draws (see
## RoadMesh.centre_line()), with the ladders it climbs.
func route_from(start: Vector2i) -> Route:
	var way := Route.new()
	way.curve = Curve3D.new()
	way.curve.bake_interval = 0.05 * grid.hex_size
	var cells := route_to_camp(start)
	var walked := 0.0
	var last := Vector3.INF
	var climb_start := -1.0
	for i in range(1, cells.size()):
		var from := cells[i - 1]
		var to := cells[i]
		var line := RoadMesh.centre_line(grid, from, to)
		for j in line.size():
			# Each segment starts where the last one ended.
			if i > 1 and j == 0:
				continue
			var point := line[j]
			var spot := Vector3(point.point.x,
					RoadMesh.height_at(grid, from, to, point.point, point.blend), point.point.y)
			var before := walked
			if last != Vector3.INF:
				walked += last.distance_to(spot)
			way.curve.add_point(spot)
			last = spot
			if point.climbing and climb_start < 0.0:
				climb_start = walked
			elif not point.climbing and climb_start >= 0.0:
				# The climb ended at the previous point, the ramp's top or foot.
				way.climbs.append(Vector2(climb_start, before))
				climb_start = -1.0
	if climb_start >= 0.0:
		way.climbs.append(Vector2(climb_start, walked))
	return way


## The direction index from one hex to a neighbouring hex, or -1 if they are
## not neighbours.
static func direction_between(from: Vector2i, to: Vector2i) -> int:
	return HexGrid.DIRECTIONS.find(to - from)


func _add(hex: Vector2i, previous: Vector2i, heading: int, exits: Array[int]) -> void:
	var cell := Cell.new()
	cell.hex = hex
	cell.previous = previous
	cell.heading = heading
	cell.exits = exits
	_cells[hex] = cell
	if previous != HexGrid.NO_HEX:
		_cells[previous].next.append(hex)
	_history.append(hex)
