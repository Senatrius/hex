class_name RoadNetwork
extends RefCounted

const FIRST_PIECE := 2
const LAVA_CLEARANCE := 0.12

class Route:
	var curve: Curve3D
	var climbs := PackedVector2Array()
	var decks := PackedVector2Array()
	var nodes: Array[Cell] = []
	var cells: Array[Vector2i] = []
	var raid_site := -1
	var raid_distance := INF


class Cell extends RoadSpot:
	var previous: Cell
	var heading := -1
	var exits: Array[int] = []
	var next: Array[Cell] = []
	var over_water := false

	func next_in(direction: int) -> Cell:
		var target := hex + HexGrid.DIRECTIONS[direction]
		for cell in next:
			if cell.hex == target:
				return cell
		return null


class Exit:
	var node: Cell
	var cell: Vector2i
	var direction: int
	var target: Vector2i

	func _init(p_node: Cell, p_direction: int) -> void:
		node = p_node
		cell = p_node.hex
		direction = p_direction
		target = cell + HexGrid.DIRECTIONS[p_direction]


var grid: HexGrid
var camp := HexGrid.NO_HEX
var bend := 0.7
var path_cache: Dictionary = {}
var blocked: Dictionary[Vector2i, bool] = {}
var spannable: Dictionary[Vector2i, bool] = {}
var site_cells: Dictionary[Vector2i, int] = {}
var sites: Array[MapSite] = []
var captured: Dictionary[int, bool] = {}

var _ground: Dictionary[Vector2i, Cell] = {}
var _decks: Dictionary[Vector2i, Cell] = {}
var _history: Array[Cell] = []
var _additions: Array[int] = []
var _locked := 0


func _init(p_grid: HexGrid) -> void:
	grid = p_grid


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for cells: Dictionary in [_ground, _decks]:
			for cell: Cell in cells.values():
				cell.previous = null
				cell.next.clear()


func has_camp() -> bool:
	return camp != HexGrid.NO_HEX


func has_road() -> bool:
	return has_camp() and not _ground[camp].next.is_empty()


func has_cell(hex: Vector2i) -> bool:
	return _ground.has(hex) or _decks.has(hex)


func has_ground_cell(hex: Vector2i) -> bool:
	return _ground.has(hex)


func has_deck(hex: Vector2i) -> bool:
	return _decks.has(hex)


func get_cell(hex: Vector2i) -> Cell:
	var cell: Cell = _ground.get(hex)
	return cell if cell != null else _decks.get(hex)


func get_deck(hex: Vector2i) -> Cell:
	return _decks.get(hex)


func nodes() -> Array[Cell]:
	return _history.slice(1)


func road_cells() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for cell in nodes():
		hexes.append(cell.hex)
	return hexes


func open_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for cell in nodes():
		for direction in cell.exits:
			var target := cell.hex + HexGrid.DIRECTIONS[direction]
			if cell.next_in(direction) == null and not site_cells.has(target):
				exits.append(Exit.new(cell, direction))
	return exits


func site_exits() -> Array[Exit]:
	var exits: Array[Exit] = []
	for cell in nodes():
		if site_cells.has(cell.hex):
			continue
		for direction in cell.exits:
			if site_cells.has(cell.hex + HexGrid.DIRECTIONS[direction]):
				exits.append(Exit.new(cell, direction))
	return exits


func connected_sites() -> Array[int]:
	var connected: Array[int] = []
	for exit in site_exits():
		var site: int = site_cells[exit.target]
		if not connected.has(site):
			connected.append(site)
	return connected


func exit_onto(hex: Vector2i) -> Exit:
	for exit in open_exits():
		if exit.target == hex:
			return exit
	for exit in gate_exits():
		if exit.target == hex:
			return exit
	return null


func attach_exits() -> Array[Exit]:
	var exits := open_exits()
	exits.append_array(gate_exits())
	return exits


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


func hostile_sites() -> Array[int]:
	var hostile: Array[int] = []
	for index in connected_sites():
		if _is_settlement(index) and not captured.has(index):
			hostile.append(index)
	return hostile


func spawn_point_count() -> int:
	return open_exits().size() + hostile_sites().size()


func is_free_ground(hex: Vector2i) -> bool:
	return grid.has_hex(hex) and grid.get_height(hex) > 0 and not _ground.has(hex) \
			and not blocked.has(hex) and not site_cells.has(hex)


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


func piece_cells(exit: Exit, way: RoadPiece.Way) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var hex := exit.target
	var heading := exit.direction
	for i in way.turns.size():
		cells.append(hex)
		heading = posmod(heading + way.turns[i], 6)
		hex = grid.neighbour(hex, heading)
	return cells


func piece_exits(exit: Exit, way: RoadPiece.Way) -> Array[int]:
	var heading := exit.direction
	for turn in way.turns.slice(0, -1):
		heading = posmod(heading + turn, 6)
	var directions: Array[int] = [posmod(heading + way.turns[-1], 6)]
	for branch in way.branches:
		directions.append(posmod(heading + branch, 6))
	return directions


func plan(exit: Exit, way: RoadPiece.Way) -> Array[Cell]:
	var planned := _plan(exit, way)
	if not planned.is_empty() and not _lands(planned):
		return [] as Array[Cell]
	return planned


func strands(exit: Exit, way: RoadPiece.Way) -> bool:
	var planned := _plan(exit, way)
	return not planned.is_empty() and not _lands(planned)


static func _lands(planned: Array[Cell]) -> bool:
	if not planned[-1].deck:
		return true
	for cell in planned:
		if cell.deck and not cell.over_water:
			return false
	return true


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


func can_place(exit: Exit, way: RoadPiece.Way) -> bool:
	return not plan(exit, way).is_empty()


func closes_last_end(exit: Exit, way: RoadPiece.Way) -> bool:
	var from_open_end := _is_open(exit) and not captured.has(site_cells.get(exit.cell, -1))
	if spawn_point_count() - (1 if from_open_end else 0) > 0:
		return false
	var cells := piece_cells(exit, way)
	for direction in piece_exits(exit, way):
		var site: int = site_cells.get(cells[-1] + HexGrid.DIRECTIONS[direction], -1)
		if site < 0 or (_is_settlement(site) and not captured.has(site)):
			return false
	return true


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


func addition_count() -> int:
	return _additions.size()


func _is_open(exit: Exit) -> bool:
	var cell := exit.node
	return cell != null and _owns(cell) and exit.cell != camp \
			and cell.exits.has(exit.direction) and cell.next_in(exit.direction) == null \
			and not site_cells.has(exit.target)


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


func can_take_back() -> bool:
	return _additions.size() > maxi(_locked, FIRST_PIECE)


func take_back() -> bool:
	return can_take_back() and undo()


func lock() -> void:
	_locked = _additions.size()


func capture(index: int) -> void:
	var connection := _connection_of(index)
	if connection == null or captured.has(index):
		return
	captured[index] = true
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


func grow_captured(index: int, hex: Vector2i) -> void:
	if not captured.has(index) or _ground.has(hex):
		return
	var cell := _new_cell(hex)
	for direction in 6:
		var neighbour: Cell = _ground.get(hex + HexGrid.DIRECTIONS[direction])
		if neighbour == null or site_cells.get(neighbour.hex, -1) != index:
			cell.exits.append(direction)
			continue
		neighbour.exits.erase(posmod(direction + 3, 6))
		if cell.previous == null or depth_of(neighbour) < depth_of(cell.previous):
			cell.previous = neighbour
	cell.heading = direction_between(cell.previous.hex, hex)
	_ground[hex] = cell
	cell.previous.next.append(cell)


func route_from_site(index: int) -> Route:
	var connection := _connection_of(index)
	var cells: Array[Cell] = [_ground.get(connection.target, _new_cell(connection.target))]
	cells.append_array(chain_to_camp(connection.node))
	return route_along_cells(cells)


func chain_to_camp(start: Cell) -> Array[Cell]:
	var chain: Array[Cell] = []
	var cell := start
	while cell != null:
		chain.append(cell)
		cell = cell.previous
	return chain


func longest_way_up(start: Cell, count: int) -> Array[Cell]:
	var path: Array[Cell] = []
	var here := start
	while here != null and path.size() < count:
		path.append(here)
		var best: Cell = null
		var best_length := 0
		for ahead in here.next:
			var length := _length_up(ahead, count - path.size())
			if length > best_length:
				best = ahead
				best_length = length
		here = best
	return path


func _length_up(cell: Cell, limit: int) -> int:
	if limit <= 1:
		return 1
	var longest := 0
	for ahead in cell.next:
		longest = maxi(longest, _length_up(ahead, limit - 1))
	return 1 + longest


func depth_of(cell: Cell) -> int:
	return chain_to_camp(cell).size() - 1


func route_from_cell(start: Cell) -> Route:
	return route_along_cells(chain_to_camp(start))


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


func road_point(cell: Cell) -> Vector3:
	var to: Cell = cell.next[0] if not cell.next.is_empty() else null
	var end := Vector2.INF
	if to == null and not cell.exits.is_empty():
		var centre := grid.axial_to_world(cell.hex)
		var next := grid.axial_to_world(cell.hex + HexGrid.DIRECTIONS[cell.exits[0]])
		end = Vector2(centre.x, centre.z).lerp(Vector2(next.x, next.z), 0.4)
	return RoadMesh.piece_middle(
			RoadMesh.cached_piece(path_cache, grid, cell, cell.previous, to, bend, end))


func forget_paths() -> void:
	path_cache.clear()


static func direction_between(from: Vector2i, to: Vector2i) -> int:
	return HexGrid.DIRECTIONS.find(to - from)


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


func _deck_height(hex: Vector2i, level: int) -> float:
	var centre3 := grid.axial_to_world(hex)
	var centre := Vector2(centre3.x, centre3.z)
	var height := grid.level_to_y(level)
	if grid.get_height(hex) <= 0:
		height = maxf(height, grid.road_y(centre, 0))
	if spannable.has(hex):
		height = maxf(height, grid.surface_y(centre, grid.get_height(hex)) + LAVA_CLEARANCE * grid.hex_size)
	if _ground.has(hex):
		height = maxf(height, _ground[hex].height(grid, centre)
				+ RoadMesh.OVERPASS_CLEARANCE * grid.hex_size)
	return height


func _could_start_on(hex: Vector2i) -> bool:
	if is_free_ground(hex):
		return true
	if not grid.has_hex(hex) or _decks.has(hex) or site_cells.has(hex):
		return false
	return spannable.has(hex) or (grid.get_height(hex) == 0 and not blocked.has(hex))


func _owns(cell: Cell) -> bool:
	return (_decks.get(cell.hex) if cell.deck else _ground.get(cell.hex)) == cell


func _is_settlement(index: int) -> bool:
	return index >= 0 and index < sites.size() and sites[index].is_settlement()


func _connection_of(index: int) -> Exit:
	for exit in site_exits():
		if site_cells[exit.target] == index:
			return exit
	return null


func _new_cell(hex: Vector2i) -> Cell:
	var cell := Cell.new()
	cell.hex = hex
	cell.level = maxi(grid.get_height(hex), 0)
	return cell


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


func save_state() -> Dictionary:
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
