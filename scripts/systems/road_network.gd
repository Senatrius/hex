class_name RoadNetwork
extends RefCounted
## The road enemies walk: a tree of cells growing out from the camp. Every cell
## knows the cell before it (towards the camp), the cells after it, and the
## directions it leaves in (its exits; a fork has more than one). An exit
## nothing is built onto is an open end: enemies spawn at its cell, and the
## next piece goes onto the cell it points at. An exit pointing into a site (a
## settlement) connects that site instead: it is closed, and no
## enemies spawn there. A connected settlement that isn't captured yet is
## hostile: it is a spawn point of its own. Captured settlements join the road
## (see capture()): pieces can be laid from any free cell touching them, and
## enemies on those roads walk through the settlement on their way. The road
## always keeps at least one spawn point (an open end or a hostile
## settlement).
##
## Pieces are laid as lists of turns (see RoadPiece.turns): each cell's exit
## turns the road by that many 60 degree steps, clockwise seen from above (the
## order of HexGrid.DIRECTIONS).
##
## A road cell is on the ground or on a bridge deck. Going from one cell to the
## next hex (see plan()):
## - land less than a cliff away from the cell's level: road on the ground;
## - a cliff up or down to free land: only a ladder (and only from the ground);
## - water, lava, a cliff drop below, or the player's own road: only a bridge card,
##   whose deck keeps the level it took off from (raised to clear road under
##   it). A deck takes only the air: the ground under it stays free for road
##   (an underpass), though not for towers. A hex holds at most one deck: two
##   bridges can't cross.
## - Over water or lava a bridge can end on its deck and be carried on by another
##   bridge card. Over air (a drop, or the road) it can't: a bridge card that
##   spans any air must land, its last cell on the ground (see lands()). So a
##   bridge crosses a gap as wide as the card allows, and the road always comes
##   back down to the terrain.
## So a hex can hold one ground cell and one deck cell.


## Additions before the first piece: the camp and the first road cell.
const FIRST_PIECE := 2
## How far a bridge deck stays above lava (a part of hex_size).
const LAVA_CLEARANCE := 0.12

## The way an enemy walks from an open end to the camp.
class Route:
	## The path, in map space, along the road's centre line.
	var curve: Curve3D
	## Stretches of it that climb a ladder, as (from, to) distances along the
	## curve.
	var climbs := PackedVector2Array()
	## Stretches of it on a bridge deck, as (from, to) distances along the
	## curve.
	var decks := PackedVector2Array()
	## The cells it passes, in order.
	var nodes: Array[Cell] = []
	## Their hexes (a hex may come twice: over and under a bridge).
	var cells: Array[Vector2i] = []
	## For raiders (see raid_route()): the settlement it raids, or -1, and how
	## far along the curve it gets there.
	var raid_site := -1
	var raid_distance := INF


class Cell extends RoadSpot:
	## The cell before this one, towards the camp. Null for the camp.
	var previous: Cell
	## Direction (index into HexGrid.DIRECTIONS) the road travels from
	## `previous` into this cell. -1 for the camp.
	var heading := -1
	## Directions the road leaves this cell in: one, or more at a fork.
	var exits: Array[int] = []
	var next: Array[Cell] = []
	## For a deck: whether it spans water or lava (not air: a drop or the road).
	var over_water := false

	## The cell built onto it in `direction`, or null.
	func next_in(direction: int) -> Cell:
		var target := hex + HexGrid.DIRECTIONS[direction]
		for cell in next:
			if cell.hex == target:
				return cell
		return null


## A way out of a road cell that nothing is built onto yet: an open end.
## Enemies spawn at its cell, and the next piece goes on its target.
class Exit:
	## The road cell it leaves.
	var node: Cell
	## That cell's hex.
	var cell: Vector2i
	## Index into HexGrid.DIRECTIONS.
	var direction: int
	## The cell a piece laid here starts on.
	var target: Vector2i

	func _init(p_node: Cell, p_direction: int) -> void:
		node = p_node
		cell = p_node.hex
		direction = p_direction
		target = cell + HexGrid.DIRECTIONS[p_direction]


var grid: HexGrid
var camp := HexGrid.NO_HEX
## How round the road's turns are (see RoadMesh.piece()): 0 turns sharply at
## a cell's centre, 1 curves across the whole cell. Set by RoadBuilder.
var bend := 0.7
## The road's path through each cell, kept (see RoadMesh.cached_piece()).
## Cleared by forget_paths().
var path_cache: Dictionary = {}
## Cells the road may not run through, such as towers.
var blocked: Dictionary[Vector2i, bool] = {}
## Of the blocked cells, those a bridge may still cross (lava).
var spannable: Dictionary[Vector2i, bool] = {}
## Site cells (settlements), each with its site's index (see
## MapGenerator.site_cells). The road can't run through them; exits pointing
## into them connect the site.
var site_cells: Dictionary[Vector2i, int] = {}
## The map's sites (see MapGenerator.sites).
var sites: Array[MapSite] = []
## Captured settlements, by site index.
var captured: Dictionary[int, bool] = {}

## Road cells on the ground, and on bridge decks, by hex.
var _ground: Dictionary[Vector2i, Cell] = {}
var _decks: Dictionary[Vector2i, Cell] = {}
## Every cell in the order it was added, camp first.
var _history: Array[Cell] = []
## How many cells each addition added (the camp, the first cell, each piece),
## in order, so undo() takes back a whole piece.
var _additions: Array[int] = []
## Additions before this many are locked in (see lock()): undo() stops there.
var _locked := 0


func _init(p_grid: HexGrid) -> void:
	grid = p_grid


func _notification(what: int) -> void:
	# Cells link both ways (previous and next), a reference cycle that would
	# keep them alive: break it when the road goes.
	if what == NOTIFICATION_PREDELETE:
		for cells: Dictionary in [_ground, _decks]:
			for cell: Cell in cells.values():
				cell.previous = null
				cell.next.clear()


func has_camp() -> bool:
	return camp != HexGrid.NO_HEX


## True once the first road cell next to the camp is placed.
func has_road() -> bool:
	return has_camp() and not _ground[camp].next.is_empty()


## Whether `hex` has road on it, on the ground or a deck.
func has_cell(hex: Vector2i) -> bool:
	return _ground.has(hex) or _decks.has(hex)


func has_ground_cell(hex: Vector2i) -> bool:
	return _ground.has(hex)


func has_deck(hex: Vector2i) -> bool:
	return _decks.has(hex)


## The road cell on `hex`: the one on the ground if there is one, else the
## deck's, else null.
func get_cell(hex: Vector2i) -> Cell:
	var cell: Cell = _ground.get(hex)
	return cell if cell != null else _decks.get(hex)


## The deck cell over `hex`, or null.
func get_deck(hex: Vector2i) -> Cell:
	return _decks.get(hex)


## The road cells on `hex`: none, one, or the ground's and a deck's.
func cells_at(hex: Vector2i) -> Array[Cell]:
	var found: Array[Cell] = []
	if _ground.has(hex):
		found.append(_ground[hex])
	if _decks.has(hex):
		found.append(_decks[hex])
	return found


## The camp's cell, or null.
func camp_cell() -> Cell:
	return _ground.get(camp)


## Every road cell after the camp, in the order they were placed.
func nodes() -> Array[Cell]:
	return _history.slice(1)


## The hexes of every road cell after the camp, in the order they were placed
## (a hex comes twice if it has road on the ground and a deck).
func road_cells() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for cell in nodes():
		hexes.append(cell.hex)
	return hexes


## Every exit nothing is built onto yet, in the order their cells were placed.
## A fork's cell can have several.
func open_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for cell in nodes():
		for direction in cell.exits:
			var target := cell.hex + HexGrid.DIRECTIONS[direction]
			if cell.next_in(direction) == null and not site_cells.has(target):
				exits.append(Exit.new(cell, direction))
	return exits


## Every exit that points into a site: the road's connections to them.
func site_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for cell in nodes():
		if site_cells.has(cell.hex):
			continue
		for direction in cell.exits:
			if site_cells.has(cell.hex + HexGrid.DIRECTIONS[direction]):
				exits.append(Exit.new(cell, direction))
	return exits


## The sites the road connects to (indices, see site_cells), each once.
func connected_sites() -> Array[int]:
	var connected: Array[int] = []
	for exit in site_exits():
		var site: int = site_cells[exit.target]
		if not connected.has(site):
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
		if not captured.has(site_cells[hex]) or not _ground.has(hex):
			continue
		var cell := _ground[hex]
		for direction in cell.exits:
			var target := hex + HexGrid.DIRECTIONS[direction]
			if not taken.has(target) and cell.next_in(direction) == null and _could_start_on(target):
				taken[target] = true
				exits.append(Exit.new(cell, direction))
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


## Whether `hex` is free land for road on the ground: not water, a site, a
## tower or ground road (a deck over it is fine: an underpass).
func is_free_ground(hex: Vector2i) -> bool:
	return grid.has_hex(hex) and grid.get_height(hex) > 0 and not _ground.has(hex) \
			and not blocked.has(hex) and not site_cells.has(hex)


## Whether a hex is free for a tower: land with no road on it or over it, no
## tower and no site.
func can_build_on(hex: Vector2i) -> bool:
	return is_free_ground(hex) and not _decks.has(hex)


func set_camp(hex: Vector2i) -> bool:
	if has_camp() or not can_build_on(hex):
		return false
	camp = hex
	var cell := _new_cell(hex)
	_link(cell, null, -1, [] as Array[int])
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
	_link(_new_cell(hex), _ground[camp], heading, [heading] as Array[int])
	_additions.append(1)
	return true


## The hexes a piece played this way would fill, laid onto `exit`, in order
## (some may be off the map or taken): the first on the exit's target, each
## next one where the one before leaves to.
func piece_cells(exit: Exit, way: RoadPiece.Way) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hex := exit.target
	var heading := exit.direction
	for i in way.turns.size():
		cells.append(hex)
		heading = posmod(heading + way.turns[i], 6)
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


## The cells a piece played this way onto `exit` would become (not linked into
## the road yet), each on the ground or a deck; empty if it doesn't fit: the
## exit isn't open, a hex can't take it (see the class doc), it crosses
## itself, it closes the road's last open end (see closes_last_end()), or it
## is a bridge over air that doesn't land (see lands()).
func plan(exit: Exit, way: RoadPiece.Way) -> Array[Cell]:
	var planned := _plan(exit, way)
	if not planned.is_empty() and not _lands(planned):
		return [] as Array[Cell]
	return planned


## Whether a piece played this way onto `exit` would fit but for not landing:
## a bridge over air whose last cell is still on a deck.
func strands(exit: Exit, way: RoadPiece.Way) -> bool:
	var planned := _plan(exit, way)
	return not planned.is_empty() and not _lands(planned)


## Whether planned cells are allowed to end where they do: anything ends on
## the ground, and a bridge that spans only water or lava may end on its deck.
static func _lands(planned: Array[Cell]) -> bool:
	if not planned[-1].deck:
		return true
	for cell in planned:
		if cell.deck and not cell.over_water:
			return false
	return true


## plan() without the landing rule.
func _plan(exit: Exit, way: RoadPiece.Way) -> Array[Cell]:
	var planned: Array[Cell] = []
	if exit == null or way.turns.is_empty() or not _is_open(exit) or closes_last_end(exit, way):
		return planned
	var seen: Dictionary[Vector2i, bool] = {}
	var from := exit.node
	for hex in piece_cells(exit, way):
		if seen.has(hex):
			return [] as Array[Cell]
		var cell := _step(from, hex, way)
		if cell == null:
			return [] as Array[Cell]
		seen[hex] = true
		planned.append(cell)
		from = cell
	return planned


## Whether a piece played this way fits onto `exit` (see plan()).
func can_place(exit: Exit, way: RoadPiece.Way) -> bool:
	return not plan(exit, way).is_empty()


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


## Lays a piece onto an open exit. Returns the hexes it filled, or an empty
## array if it doesn't fit.
func place(exit: Exit, way: RoadPiece.Way) -> Array[Vector2i]:
	var planned := plan(exit, way)
	var hexes: Array[Vector2i] = []
	if planned.is_empty():
		return hexes
	var previous := exit.node
	var heading := exit.direction
	for i in planned.size():
		var leaves: Array[int] = [posmod(heading + way.turns[i], 6)]
		if i == planned.size() - 1:
			leaves = piece_exits(exit, way)
		_link(planned[i], previous, heading, leaves)
		previous = planned[i]
		heading = leaves[0]
		hexes.append(planned[i].hex)
	_additions.append(planned.size())
	return hexes


## How many additions (the camp, the first cell, then each piece) the road
## has been built from.
func addition_count() -> int:
	return _additions.size()


func _is_open(exit: Exit) -> bool:
	var cell := exit.node
	return cell != null and _owns(cell) and exit.cell != camp \
			and cell.exits.has(exit.direction) and cell.next_in(exit.direction) == null \
			and not site_cells.has(exit.target)


## Takes back the most recent addition: the last piece laid, or the first road
## cell, or the camp. Returns false when there is nothing to undo.
func undo() -> bool:
	if _additions.size() <= _locked:
		return false
	for i in _additions.pop_back():
		var cell: Cell = _history.pop_back()
		if cell.previous != null:
			cell.previous.next.erase(cell)
		else:
			camp = HexGrid.NO_HEX
		if cell.deck:
			_decks.erase(cell.hex)
		else:
			_ground.erase(cell.hex)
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
	var parents: Dictionary[Vector2i, Cell] = {root: connection.node}
	while not open.is_empty():
		var hex: Vector2i = open.pop_front()
		var previous: Cell = parents[hex]
		var exits: Array[int] = []
		var cell := _new_cell(hex)
		for direction in 6:
			var neighbour := hex + HexGrid.DIRECTIONS[direction]
			if site_cells.get(neighbour, -1) != index:
				exits.append(direction)
			elif not parents.has(neighbour):
				parents[neighbour] = cell
				open.append(neighbour)
		cell.previous = previous
		cell.heading = direction_between(previous.hex, hex)
		cell.exits = exits
		_ground[hex] = cell
		previous.next.append(cell)


## Makes `hex`, which captured settlement `index` just grew into (see
## MapGenerator.grow_site()), part of the road tree: reached through the
## settlement cell next to it that is nearest the camp.
func grow_captured(index: int, hex: Vector2i) -> void:
	if not captured.has(index) or _ground.has(hex):
		return
	var cell := _new_cell(hex)
	for direction in 6:
		var neighbour: Cell = _ground.get(hex + HexGrid.DIRECTIONS[direction])
		if neighbour == null or site_cells.get(neighbour.hex, -1) != index:
			cell.exits.append(direction)
			continue
		# No way out of the settlement there any more.
		neighbour.exits.erase(posmod(direction + 3, 6))
		if cell.previous == null or depth_of(neighbour) < depth_of(cell.previous):
			cell.previous = neighbour
	cell.heading = direction_between(cell.previous.hex, hex)
	_ground[hex] = cell
	cell.previous.next.append(cell)


## The way a settlement's enemies walk to the camp: out of the cell the road
## reaches, then down that road.
func route_from_site(index: int) -> Route:
	var connection := _connection_of(index)
	var cells: Array[Cell] = [_ground.get(connection.target, _new_cell(connection.target))]
	cells.append_array(chain_to_camp(connection.node))
	return route_along_cells(cells)


## The cells an enemy walks from `start` to the camp, both included.
func chain_to_camp(start: Cell) -> Array[Cell]:
	var chain: Array[Cell] = []
	var cell := start
	while cell != null:
		chain.append(cell)
		cell = cell.previous
	return chain


## The hexes an enemy walks from the road cell on `start` (see get_cell()) to
## the camp, both included.
func route_to_camp(start: Vector2i) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	var cell := get_cell(start)
	if cell == null:
		return hexes
	for step in chain_to_camp(cell):
		hexes.append(step.hex)
	return hexes


## The road cells built onto `cell`, away from the camp (more than one at a
## fork; empty at an open end).
func upstream_of(cell: Cell) -> Array[Cell]:
	return cell.next.duplicate() if cell != null else ([] as Array[Cell])


## Up to `count` cells from `start` away from the camp, taking the longest
## branch at forks.
func longest_way_up(start: Cell, count: int) -> Array[Cell]:
	var path: Array[Cell] = []
	var here := start
	while here != null and path.size() < count:
		path.append(here)
		var best: Cell = null
		var best_length := 0
		for ahead in upstream_of(here):
			var length := _length_up(ahead, count - path.size())
			if length > best_length:
				best = ahead
				best_length = length
		here = best
	return path


## How far the road goes from `cell` away from the camp, counting up to
## `limit` cells (enough to pick a branch without walking the whole tree).
func _length_up(cell: Cell, limit: int) -> int:
	if limit <= 1:
		return 1
	var longest := 0
	for ahead in upstream_of(cell):
		longest = maxi(longest, _length_up(ahead, limit - 1))
	return 1 + longest


## The hexes of the road cells built onto the road cell on `hex` (see
## get_cell()), away from the camp.
func upstream(hex: Vector2i) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for cell in upstream_of(get_cell(hex)):
		hexes.append(cell.hex)
	return hexes


## A route along linked road cells given by hex, the first one first, as
## enemies would walk it. Each hex after the first is the cell linked to the
## one before (before or after it on the road).
func route_along(hexes: Array[Vector2i]) -> Route:
	var cells: Array[Cell] = []
	var cell := get_cell(hexes[0]) if not hexes.is_empty() else null
	for i in hexes.size():
		if i > 0:
			cell = _linked(cell, hexes[i])
		if cell == null:
			break
		cells.append(cell)
	return route_along_cells(cells)


## Steps along the road from the camp to `cell` (0 for the camp, 1 for the
## first road cell).
func depth_of(cell: Cell) -> int:
	return chain_to_camp(cell).size() - 1


## Steps along the road from the camp to the road cell on `hex` (see
## get_cell()), or -1 if it isn't road.
func depth(hex: Vector2i) -> int:
	var cell := get_cell(hex)
	return depth_of(cell) if cell != null else -1


## The way an enemy walks from the road cell on `start` (see get_cell()) to
## the camp: along the road's centre line (see RoadMesh.centre_line()), with
## the ladders it climbs.
func route_from(start: Vector2i) -> Route:
	return route_along_cells(chain_to_camp(get_cell(start)))


## The way an enemy walks from `start` to the camp.
func route_from_cell(start: Cell) -> Route:
	return route_along_cells(chain_to_camp(start))


## A raider's way: from where `route` starts to the nearest of the
## settlements `targets` (site indices; nearest along the road), into its
## nearest cell, then back out and on to the camp. Null if `targets` has
## none in the road.
func raid_route(route: Route, targets: Array[int]) -> Route:
	var from := route.nodes
	if from.is_empty():
		return null
	var position_on_route: Dictionary[Cell, int] = {}
	for i in from.size():
		position_on_route[from[i]] = i
	var best_cost := -1
	var best_site := -1
	var best_way: Array[Cell] = []
	for index in targets:
		for hex in sites[index].cells:
			if not _ground.has(hex):
				continue
			# Its way to the camp meets ours where it first steps onto our route.
			var home := chain_to_camp(_ground[hex])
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
	var there := route_along_cells(best_way)
	var whole := best_way.duplicate()
	whole.append_array(chain_to_camp(best_way[-1]).slice(1))
	var way := route_along_cells(whole)
	way.raid_site = best_site
	way.raid_distance = there.curve.get_baked_length()
	return way


## A route along neighbouring cells, the first one first: through each cell
## along its piece of road (see RoadMesh.piece()), so enemies walk where the
## road is drawn.
func route_along_cells(cells: Array[Cell]) -> Route:
	var way := Route.new()
	way.nodes = cells.duplicate()
	for cell in cells:
		way.cells.append(cell.hex)
	way.curve = Curve3D.new()
	way.curve.bake_interval = 0.05 * grid.hex_size
	var walked := 0.0
	var last := Vector3.INF
	var climb_start := -1.0
	var deck_start := -1.0
	for i in cells.size():
		var from: Cell = cells[i - 1] if i > 0 else null
		var to: Cell = cells[i + 1] if i + 1 < cells.size() else null
		var path := RoadMesh.cached_piece(path_cache, grid, cells[i], from, to, bend)
		for j in path.size():
			# Each piece starts where the last one ended.
			if i > 0 and j == 0:
				continue
			var point := path[j]
			var before := walked
			if last != Vector3.INF:
				var step := last.distance_to(point.position)
				if step < 1e-5:
					continue
				walked += step
			way.curve.add_point(point.position)
			last = point.position
			var climbing := point.kind == RoadMesh.KIND_LADDER
			var on_deck := point.kind == RoadMesh.KIND_BRIDGE
			if climbing and climb_start < 0.0:
				climb_start = before
			elif not climbing and climb_start >= 0.0:
				# The climb ended at the previous point, the ramp's top or foot.
				way.climbs.append(Vector2(climb_start, before))
				climb_start = -1.0
			if on_deck and deck_start < 0.0:
				deck_start = before
			elif not on_deck and deck_start >= 0.0:
				way.decks.append(Vector2(deck_start, before))
				deck_start = -1.0
	if climb_start >= 0.0:
		way.climbs.append(Vector2(climb_start, walked))
	if deck_start >= 0.0:
		way.decks.append(Vector2(deck_start, walked))
	return way


## Where the road runs through `cell`, at its middle (map space): the point
## things standing on the cell's road go (see RoadMesh.piece_middle()). The
## road curves at turns, so this isn't always the hex's centre.
func road_point(cell: Cell) -> Vector3:
	var to: Cell = cell.next[0] if not cell.next.is_empty() else null
	var end := Vector2.INF
	if to == null and not cell.exits.is_empty():
		var centre := grid.axial_to_world(cell.hex)
		var next := grid.axial_to_world(cell.hex + HexGrid.DIRECTIONS[cell.exits[0]])
		end = Vector2(centre.x, centre.z).lerp(Vector2(next.x, next.z), 0.4)
	return RoadMesh.piece_middle(
			RoadMesh.cached_piece(path_cache, grid, cell, cell.previous, to, bend, end))


## Forgets the road's paths (after the terrain under the road changes).
func forget_paths() -> void:
	path_cache.clear()


## The direction index from one hex to a neighbouring hex, or -1 if they are
## not neighbours.
static func direction_between(from: Vector2i, to: Vector2i) -> int:
	return HexGrid.DIRECTIONS.find(to - from)


## What going from road cell `from` onto `hex` makes, for a piece played
## `way`: a ground or deck cell (not linked yet), or null if it can't go
## there. See the class doc.
func _step(from: Cell, hex: Vector2i, way: RoadPiece.Way) -> Cell:
	if not grid.has_hex(hex) or site_cells.has(hex) or hex == camp:
		return null
	if is_free_ground(hex):
		var level := grid.get_height(hex)
		var gap := absi(from.level - level)
		if gap < grid.cliff_levels or (way.crosses_cliffs and not from.deck):
			return _new_cell(hex)
	var is_lava := spannable.has(hex)
	if not way.bridge or _decks.has(hex) or (blocked.has(hex) and not is_lava):
		return null
	var below := grid.get_height(hex)
	# Nothing a cliff above the deck can be spanned (it would be inside it).
	if below >= from.level + grid.cliff_levels:
		return null
	if below > 0 and below > from.level - grid.cliff_levels and not _ground.has(hex) and not is_lava:
		return null
	var deck := Cell.new()
	deck.hex = hex
	deck.deck = true
	deck.over_water = below == 0 or is_lava
	deck.level = from.level
	deck.deck_y = _deck_height(hex, from.level)
	return deck


## A deck's height over `hex`, keeping `level`: that level's road height, and
## clear of the water, the lava or the player's road under it.
func _deck_height(hex: Vector2i, level: int) -> float:
	var centre3 := grid.axial_to_world(hex)
	var centre := Vector2(centre3.x, centre3.z)
	# The level it keeps, not the ground under it.
	var height := grid.level_to_y(level)
	if grid.get_height(hex) <= 0:
		height = maxf(height, grid.road_y(centre, 0))
	if spannable.has(hex):
		height = maxf(height, grid.surface_y(centre, grid.get_height(hex)) + LAVA_CLEARANCE * grid.hex_size)
	if _ground.has(hex):
		height = maxf(height, _ground[hex].height(grid, centre)
				+ RoadMesh.OVERPASS_CLEARANCE * grid.hex_size)
	return height


## Whether a piece could start on `hex` from a gate: free ground, or water or lava
## a bridge could span.
func _could_start_on(hex: Vector2i) -> bool:
	if is_free_ground(hex):
		return true
	if not grid.has_hex(hex) or _decks.has(hex) or site_cells.has(hex):
		return false
	return spannable.has(hex) or (grid.get_height(hex) == 0 and not blocked.has(hex))


## The road cell on `hex` linked to `cell` (built onto it or before it), or
## null.
func _linked(cell: Cell, hex: Vector2i) -> Cell:
	if cell == null:
		return null
	if cell.previous != null and cell.previous.hex == hex:
		return cell.previous
	for after in cell.next:
		if after.hex == hex:
			return after
	return null


## Whether `cell` is part of this road (a captured settlement's cells too).
func _owns(cell: Cell) -> bool:
	return (_decks.get(cell.hex) if cell.deck else _ground.get(cell.hex)) == cell


func _is_settlement(index: int) -> bool:
	return index >= 0 and index < sites.size() and sites[index].is_settlement()


## The first exit of the road pointing into site `index`, or null.
func _connection_of(index: int) -> Exit:
	for exit in site_exits():
		if site_cells[exit.target] == index:
			return exit
	return null


## A ground cell on `hex` (not linked yet).
func _new_cell(hex: Vector2i) -> Cell:
	var cell := Cell.new()
	cell.hex = hex
	cell.level = maxi(grid.get_height(hex), 0)
	return cell


## Adds `cell` to the road after `previous` (null for the camp).
func _link(cell: Cell, previous: Cell, heading: int, exits: Array[int]) -> void:
	cell.previous = previous
	cell.heading = heading
	cell.exits = exits
	if cell.deck:
		_decks[cell.hex] = cell
	else:
		_ground[cell.hex] = cell
	if previous != null:
		previous.next.append(cell)
	_history.append(cell)


## The road as plain values. (Not what blocks it: whoever does says so again.)
func save_state() -> Dictionary:
	# Every cell by number: those laid, in order, then captured settlements'.
	var all: Array[Cell] = _history.duplicate()
	for cell: Cell in _ground.values():
		if not all.has(cell):
			all.append(cell)
	var numbers: Dictionary[Cell, int] = {}
	for i in all.size():
		numbers[all[i]] = i
	var cells: Array[Dictionary] = []
	for cell in all:
		cells.append({
			"hex": cell.hex,
			"level": cell.level,
			"deck": cell.deck,
			"deck_y": cell.deck_y,
			"over_water": cell.over_water,
			"heading": cell.heading,
			"exits": cell.exits,
			"previous": numbers.get(cell.previous, -1),
			"next": cell.next.map(func(after: Cell) -> int: return numbers[after]),
		})
	return {
		"camp": camp,
		"cells": cells,
		"laid": _history.size(),
		"additions": _additions,
		"locked": _locked,
		"captured": captured.keys(),
	}


## Makes this (still empty) road the one `state` was taken from.
func load_state(state: Dictionary) -> void:
	camp = state["camp"]
	var all: Array[Cell] = []
	for saved: Dictionary in state["cells"]:
		var cell := Cell.new()
		cell.hex = saved["hex"]
		cell.level = saved["level"]
		cell.deck = saved["deck"]
		cell.deck_y = saved["deck_y"]
		cell.over_water = saved["over_water"]
		cell.heading = saved["heading"]
		cell.exits.assign(saved["exits"])
		all.append(cell)
		if cell.deck:
			_decks[cell.hex] = cell
		else:
			_ground[cell.hex] = cell
	for i in all.size():
		var saved: Dictionary = state["cells"][i]
		if saved["previous"] >= 0:
			all[i].previous = all[saved["previous"]]
		for after: int in saved["next"]:
			all[i].next.append(all[after])
	_history = all.slice(0, state["laid"])
	_additions.assign(state["additions"])
	_locked = state["locked"]
	for index: int in state["captured"]:
		captured[index] = true
