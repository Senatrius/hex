class_name RoadNetwork
extends RefCounted
## The road enemies walk: a tree of cells growing out from the camp. Every cell
## knows the cell before it (towards the camp), the cells after it, and the
## directions it leaves in (its exits; a fork has more than one). An exit
## nothing is built onto is an open end: enemies spawn at its cell, and the
## next piece goes onto the cell it points at. An exit pointing into a site (a
## settlement or treasure) connects that site instead: it is closed, and no
## enemies spawn there. A connected settlement that isn't captured yet is
## hostile: it is a spawn point of its own. Captured settlements join the road
## (see capture()): pieces can be laid from any free cell touching them, and
## enemies on those roads walk through the settlement on their way. The road
## always keeps at least one spawn point (an open end or a hostile
## settlement).
##
## Pieces are laid as lists of turns (see RoadPiece.turns): each cell's exit
## turns the road by that many 60 degree steps, clockwise seen from above (the
## order of HexGrid.DIRECTIONS). Only ladders may step up or down a cliff
## (HexGrid.is_cliff()).


## Additions before the first piece: the camp and the first road cell.
const FIRST_PIECE := 2

## The way an enemy walks from an open end to the camp.
class Route:
	## The path, in map space, along the road's centre line on the terrain.
	var curve: Curve3D
	## Stretches of it that climb a ladder, as (from, to) distances along the
	## curve.
	var climbs := PackedVector2Array()
	## The cells it passes, in order.
	var cells: Array[Vector2i] = []
	## For raiders (see raid_route()): the settlement it raids, or -1, and how
	## far along the curve it gets there.
	var raid_site := -1
	var raid_distance := INF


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
	## True for an overpass's first cell: its exit jumps over the road cell
	## ahead onto the cell beyond, which the same piece always fills. So the
	## exit is never open and never points into a site.
	var jumps := false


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
## The map's sites (see MapGenerator.sites), to tell settlements from
## treasures.
var sites: Array[MapSite] = []
## Captured settlements, by site index.
var captured: Dictionary[int, bool] = {}

var _cells: Dictionary[Vector2i, Cell] = {}
## Every cell in the order it was added, camp first.
var _history: Array[Vector2i] = []
## How many cells each addition added (the camp, the first cell, each piece),
## in order, so undo() takes back a whole piece.
var _additions: Array[int] = []
## Additions before this many are locked in (see lock()): undo() stops there.
var _locked := 0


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
		if cell.jumps:
			continue
		for direction in cell.exits:
			var target := hex + HexGrid.DIRECTIONS[direction]
			if not cell.next.has(target) and not site_cells.has(target):
				exits.append(Exit.new(hex, direction))
	return exits


## Every exit that points into a site: the road's connections to them.
func site_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for hex in road_cells():
		if _cells[hex].jumps:
			continue
		for direction in _cells[hex].exits:
			if site_cells.has(hex + HexGrid.DIRECTIONS[direction]):
				exits.append(Exit.new(hex, direction))
	return exits


## The sites the road connects to (indices, see site_cells), each once.
func connected_sites() -> Array[int]:
	var connected: Array[int] = []
	for hex in road_cells():
		if _cells[hex].jumps:
			continue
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
	for exit in gate_exits():
		if exit.target == hex:
			return exit
	return null


## Every exit a piece can be laid onto: the open ends, then the gates of
## captured settlements.
func attach_exits() -> Array[Exit]:
	var exits := open_exits()
	exits.append_array(gate_exits())
	return exits


## Where pieces can be laid from a captured settlement: a way out onto every
## free cell touching it. These are not open ends: nothing spawns there until
## a piece is laid.
func gate_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	var taken: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in site_cells:
		if not captured.has(site_cells[hex]) or not _cells.has(hex):
			continue
		var cell := _cells[hex]
		for direction in cell.exits:
			var target := hex + HexGrid.DIRECTIONS[direction]
			if not taken.has(target) and not cell.next.has(target) and can_lay_on(target, true):
				taken[target] = true
				exits.append(Exit.new(hex, direction))
	return exits


## Connected settlements not captured yet (site indices): spawn points of
## their own.
func hostile_sites() -> Array[int]:
	var hostile: Array[int] = []
	for index in connected_sites():
		if _is_settlement(index) and not captured.has(index):
			hostile.append(index)
	return hostile


## Every open end and hostile settlement: where enemies come from.
func spawn_point_count() -> int:
	return open_exits().size() + hostile_sites().size()


## Whether road can be laid on a hex: free land, or free water for a bridge.
func can_lay_on(hex: Vector2i, on_water: bool) -> bool:
	if on_water and grid.has_hex(hex) and grid.get_height(hex) == 0:
		return not _cells.has(hex) and not blocked.has(hex) and not site_cells.has(hex)
	return can_build_on(hex)


## Whether a hex is free land: not water, road, a tower or a site. Towers need
## this; road needs it too, except bridges (see can_lay_on()).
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


## The cells a piece played this way would fill, laid onto `exit`, in order
## (some may be off the map or taken): the first on the exit's target, each
## next one where the one before leaves to. An overpass skips the cell after
## its first one (see bridged_cell()).
func piece_cells(exit: Exit, way: RoadPiece.Way) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hex := exit.target
	var heading := exit.direction
	for i in way.turns.size():
		cells.append(hex)
		heading = posmod(heading + way.turns[i], 6)
		hex = grid.neighbour(hex, heading)
		if way.overpass and i == 0:
			hex = grid.neighbour(hex, heading)
	return cells


## The cell an overpass played this way onto `exit` bridges over, or
## HexGrid.NO_HEX for other pieces.
func bridged_cell(exit: Exit, way: RoadPiece.Way) -> Vector2i:
	if not way.overpass:
		return HexGrid.NO_HEX
	return grid.neighbour(exit.target, posmod(exit.direction + way.turns[0], 6))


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
## cell it fills is free land (or water, for a bridge), it doesn't cross
## itself, it only steps up or down cliffs if it is a ladder, an overpass
## bridges over road, and it doesn't close the road's last open end (see
## closes_last_end()).
func can_place(exit: Exit, way: RoadPiece.Way) -> bool:
	if exit == null or way.turns.is_empty() or not _is_open(exit):
		return false
	if closes_last_end(exit, way):
		return false
	if way.overpass:
		var below := bridged_cell(exit, way)
		if not _cells.has(below) or below == camp or site_cells.has(below):
			return false
	var seen: Dictionary[Vector2i, bool] = {}
	var previous := exit.cell
	for hex in piece_cells(exit, way):
		if not can_lay_on(hex, way.crosses_water) or seen.has(hex):
			return false
		if not way.crosses_cliffs and grid.is_cliff(previous, hex):
			return false
		seen[hex] = true
		previous = hex
	return true


## Whether laying a piece this way onto `exit` would leave the road with no
## open end: every exit it adds points into a site, and `exit` was the last
## one. Then no enemies could spawn, so it isn't allowed.
func closes_last_end(exit: Exit, way: RoadPiece.Way) -> bool:
	var from_open_end := _is_open(exit) and not captured.has(site_cells.get(exit.cell, -1))
	if spawn_point_count() - (1 if from_open_end else 0) > 0:
		return false
	var cells := piece_cells(exit, way)
	for direction in piece_exits(exit, way):
		var site: int = site_cells.get(cells[-1] + HexGrid.DIRECTIONS[direction], -1)
		# A new open end, or a newly connected (so hostile) settlement.
		if site < 0 or (_is_settlement(site) and not captured.has(site)):
			return false
	return true


## Lays a piece onto an open exit. Returns the cells it filled, or an empty
## array if it doesn't fit.
func place(exit: Exit, way: RoadPiece.Way) -> Array[Vector2i]:
	if not can_place(exit, way):
		return []
	var cells := piece_cells(exit, way)
	var previous := exit.cell
	var heading := exit.direction
	for i in cells.size():
		var leaves: Array[int] = [posmod(heading + way.turns[i], 6)]
		if i == cells.size() - 1:
			leaves = piece_exits(exit, way)
		_add(cells[i], previous, heading, leaves)
		_cells[cells[i]].jumps = way.overpass and i == 0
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
	return cell != null and exit.cell != camp and not cell.jumps \
			and cell.exits.has(exit.direction) \
			and not cell.next.has(exit.target) and not site_cells.has(exit.target)


## Takes back the most recent addition: the last piece laid, or the first road
## cell, or the camp. Returns false when there is nothing to undo.
func undo() -> bool:
	if _additions.size() <= _locked:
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


## Whether take_back() has a piece to take: one laid after the first road
## cell, and not locked in.
func can_take_back() -> bool:
	return _additions.size() > maxi(_locked, FIRST_PIECE)


## Takes back the most recent piece laid (never the camp or the first road
## cell, nor anything locked in). Returns false when there is none.
func take_back() -> bool:
	return can_take_back() and undo()


## Locks the road built so far in: undo() can't take it back any more. Done
## when a settlement is captured, so its connection can't be unpicked.
func lock() -> void:
	_locked = _additions.size()


## Makes a connected settlement part of the road: its cells join the road
## tree, linked through the settlement towards the road that connected it, so
## enemies on roads laid from it walk through it to the camp. Its cells lead
## out onto every neighbour that isn't part of it (see gate_exits()).
func capture(index: int) -> void:
	var connection := _connection_of(index)
	if connection == null or captured.has(index):
		return
	captured[index] = true
	# Walk the settlement outwards from the cell the road reaches, so each cell
	# leads back towards that road.
	var root := connection.target
	var open: Array[Vector2i] = [root]
	var parents: Dictionary[Vector2i, Vector2i] = {root: connection.cell}
	while not open.is_empty():
		var hex: Vector2i = open.pop_front()
		var previous: Vector2i = parents[hex]
		var exits: Array[int] = []
		for direction in 6:
			var neighbour := hex + HexGrid.DIRECTIONS[direction]
			if site_cells.get(neighbour, -1) != index:
				exits.append(direction)
			elif not parents.has(neighbour):
				parents[neighbour] = hex
				open.append(neighbour)
		var cell := Cell.new()
		cell.hex = hex
		cell.previous = previous
		cell.heading = direction_between(previous, hex)
		cell.exits = exits
		_cells[hex] = cell
		_cells[previous].next.append(hex)


## The way a settlement's enemies walk to the camp: out of the cell the road
## reaches, then down that road.
func route_from_site(index: int) -> Route:
	var connection := _connection_of(index)
	var cells: Array[Vector2i] = [connection.target]
	cells.append_array(route_to_camp(connection.cell))
	return _route_along(cells)


## The cells an enemy walks from `start` to the camp, both included.
func route_to_camp(start: Vector2i) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var hex := start
	while _cells.has(hex):
		route.append(hex)
		hex = _cells[hex].previous
	return route


## The road cells built onto `hex`, away from the camp (more than one at a
## fork; empty at an open end).
func upstream(hex: Vector2i) -> Array[Vector2i]:
	var road_cell: Cell = _cells.get(hex)
	var cells: Array[Vector2i] = []
	if road_cell != null:
		cells.assign(road_cell.next)
	return cells


## A route along `cells` (neighbouring road cells, or an overpass's two), the
## first one first, as enemies would walk it.
func route_along(cells: Array[Vector2i]) -> Route:
	return _route_along(cells)


## Steps along the road from the camp to `hex` (0 for the camp, 1 for the
## first road cell), or -1 if it isn't road.
func depth(hex: Vector2i) -> int:
	return route_to_camp(hex).size() - 1


## The way an enemy walks from `start` to the camp: along the road's centre
## line on the terrain, the same line RoadMesh draws (see
## RoadMesh.centre_line()), with the ladders it climbs.
func route_from(start: Vector2i) -> Route:
	return _route_along(route_to_camp(start))


## A raider's way: from where `route` starts to the nearest of the
## settlements `targets` (site indices; nearest along the road), into its
## nearest cell, then back out and on to the camp. Null if `targets` has
## none in the road.
func raid_route(route: Route, targets: Array[int]) -> Route:
	var from := route.cells
	if from.is_empty():
		return null
	var position_on_route: Dictionary[Vector2i, int] = {}
	for i in from.size():
		position_on_route[from[i]] = i
	var best_cost := -1
	var best_site := -1
	var best_way: Array[Vector2i] = []
	for index in targets:
		for hex in sites[index].cells:
			if not _cells.has(hex):
				continue
			# Its way to the camp meets ours where it first steps onto our route.
			var home := route_to_camp(hex)
			for j in home.size():
				if not position_on_route.has(home[j]):
					continue
				var i := position_on_route[home[j]]
				if best_cost < 0 or i + j < best_cost:
					best_cost = i + j
					best_site = index
					best_way = from.slice(0, i + 1)
					var back := home.slice(0, j)
					back.reverse()
					best_way.append_array(back)
				break
	if best_site < 0:
		return null
	var there := _route_along(best_way)
	var target := best_way[-1]
	var whole := best_way.duplicate()
	whole.append_array(route_to_camp(target).slice(1))
	var way := _route_along(whole)
	way.raid_site = best_site
	way.raid_distance = there.curve.get_baked_length()
	return way


## A route along neighbouring cells, the first one first.
func _route_along(cells: Array[Vector2i]) -> Route:
	var way := Route.new()
	way.cells = cells.duplicate()
	way.curve = Curve3D.new()
	way.curve.bake_interval = 0.05 * grid.hex_size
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
					RoadMesh.height_at(grid, from, to, point.point, point.blend, point.rise),
					point.point.y)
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


func _is_settlement(index: int) -> bool:
	return index >= 0 and index < sites.size() and sites[index].is_settlement()


## The first exit of the road pointing into site `index`, or null.
func _connection_of(index: int) -> Exit:
	for exit in site_exits():
		if site_cells[exit.target] == index:
			return exit
	return null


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
