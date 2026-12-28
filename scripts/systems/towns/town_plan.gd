class_name TownPlan
extends RefCounted
## Lays out a town: a square on its middle hex, streets from there to its other
## hexes, houses facing the square, the streets and (with their backs to the
## wall) the middle, then small things in between. Everything keeps clear of
## everything else by its real footprint.
##
## The same town always gets the same plan. Hexes it grows into are planned
## last, so what stands already stays where it is.

## A building waits on the middle of a hex the town grew into: this much of it
## (a part of hex_size) stays free.
const BUILDING_ROOM := 0.45
const PROP_TRIES := 5
## Plots are kept by squares this wide (in hex sizes), to find those near by.
const SQUARE := 1.5


## Something to place.
class Item:
	## Index into TownStyle.models().
	var model := 0
	var point := Vector2.ZERO
	var scale := 1.0
	var turn := 0.0


## Ground that is taken: its outline, and a circle round it for quick checks.
class Plot:
	var outline: PackedVector2Array
	var middle := Vector2.ZERO
	var reach := 0.0

	func _init(p_outline: PackedVector2Array) -> void:
		outline = p_outline
		for point in outline:
			middle += point / outline.size()
		for point in outline:
			reach = maxf(reach, middle.distance_to(point))


## What to place, by the hex it stands on.
var items: Dictionary[Vector2i, Array] = {}

var _grid: HexGrid
var _style: TownStyle
var _models: Array[SceneryModel] = []
var _cells: Dictionary[Vector2i, bool] = {}
## Taken ground, by every square it may reach into.
var _plots: Dictionary[Vector2i, Array] = {}
var _houses_on: Dictionary[Vector2i, int] = {}
var _rng := RandomNumberGenerator.new()


func _init(grid: HexGrid, site: MapSite) -> void:
	_grid = grid
	_style = site.feature.town
	_models = _style.models()
	_rng.seed = hash(site.anchor())
	var first := site.cells.filter(func(hex: Vector2i) -> bool: return not site.grown.has(hex))
	for hex: Vector2i in first:
		_cells[hex] = true
	var square := _middle_of(site.heart(grid))
	var radius := _style.square_radius * grid.hex_size
	_take_circle(square, radius)
	_pave(_style.paving, square, radius, 0.0)
	var streets := _lay_streets(site.heart(grid))
	for i in _style.sights.size():
		var sight := [_style.houses.size() + i]
		if not _build_round(square, radius, sight, true):
			for street in streets:
				if _build_along(street[0], street[1], sight, true) or _build_along(street[1], street[0], sight, true):
					break
	_build_round(square, radius, _house_models(), false)
	for street in streets:
		_build_along(street[0], street[1], _house_models(), false)
		_build_along(street[1], street[0], _house_models(), false)
	for hex: Vector2i in first:
		_build_by_wall(hex)
	for hex: Vector2i in first:
		_scatter_props(hex)
	for hex in site.grown:
		_cells[hex] = true
		_take_circle(_middle_of(hex), BUILDING_ROOM * grid.hex_size)
		_build_by_wall(hex)
		_scatter_props(hex)


## Streets from the square to every hex, each by the shortest way: [from, to]
## in map space.
func _lay_streets(heart: Vector2i) -> Array[Array]:
	var streets: Array[Array] = []
	var reached: Dictionary[Vector2i, bool] = {heart: true}
	var open: Array[Vector2i] = [heart]
	var width := _style.street_width * _grid.hex_size
	while not open.is_empty():
		var hex: Vector2i = open.pop_front()
		for direction in HexGrid.DIRECTIONS:
			var next := hex + direction
			if reached.has(next) or not _cells.has(next):
				continue
			reached[next] = true
			open.append(next)
			var from := _middle_of(hex)
			var to := _middle_of(next)
			if hex == heart:
				from = from.move_toward(to, _style.square_radius * _grid.hex_size)
			streets.append([from, to])
			var along := (to - from).normalized()
			var across := along.orthogonal() * width * 0.5
			_take(Plot.new([from + across, to + across, to - across, from - across]))
			var count := maxi(roundi(from.distance_to(to) / width), 1)
			for i in count:
				_pave(_style.street, from.lerp(to, (i + 0.5) / count), width, _turn_to(along))
	return streets


func _pave(model: SceneryModel, point: Vector2, scale: float, turn: float) -> void:
	# Lies flat, so not across a step.
	if model != null and _is_level(point, scale * 0.5):
		_add(_models.find(model), point, scale, turn)


func _house_models() -> Array:
	return range(_style.houses.size())


## Houses round the square, facing it. `once`: only one, trying all round.
## Returns whether any fitted.
func _build_round(middle: Vector2, radius: float, choices: Array, once: bool) -> bool:
	var any := false
	var angle := _rng.randf() * TAU
	var end := angle + TAU
	while angle < end:
		var out := Vector2.from_angle(angle)
		var size := _build(middle + out * radius, -out, choices)
		any = any or size > 0.0
		if any and once:
			break
		angle += (size + _style.house_gap * _grid.hex_size if size > 0.0 else 0.15 * _grid.hex_size) \
				/ (radius + 0.2 * _grid.hex_size)
	return any


## Houses along the left of the street from `a` to `b`, facing it. As
## _build_round().
func _build_along(a: Vector2, b: Vector2, choices: Array, once: bool) -> bool:
	var any := false
	var length := a.distance_to(b)
	var along := (b - a) / length
	var left := along.orthogonal()
	var side := left * _style.street_width * 0.5 * _grid.hex_size
	var at := _rng.randf_range(0.05, 0.25) * _grid.hex_size
	while at < length:
		var size := _build(a + along * at + side, -left, choices)
		any = any or size > 0.0
		if any and once:
			break
		at += size + _style.house_gap * _grid.hex_size if size > 0.0 else 0.12 * _grid.hex_size
	return any


## Houses with their backs to the wall.
func _build_by_wall(hex: Vector2i) -> void:
	var corners := _grid.corners_2d(hex)
	for k in 6:
		if _cells.has(hex + HexGrid.DIRECTIONS[k]):
			continue
		var a := corners[k]
		var b := corners[(k + 1) % 6]
		var inward := (_middle_of(hex) - (a + b) * 0.5).normalized()
		var at := _rng.randf_range(0.15, 0.3)
		while at < 0.95:
			var size := _build(a.lerp(b, at), inward, _house_models(), true)
			at += (size + _style.house_gap * _grid.hex_size) / a.distance_to(b) if size > 0.0 else 0.12


## Puts one of `choices` at `edge` (the middle of its front, or of its back with
## `from_behind`), facing `towards`, if it fits. Returns how wide it is, or 0.
func _build(edge: Vector2, towards: Vector2, choices: Array, from_behind := false) -> float:
	var model: int = choices[_pick(choices)]
	var scale := _style.house_scale * _grid.hex_size \
			* (1.0 + _rng.randf_range(-_style.scale_variation, _style.scale_variation))
	var turn := _turn_to(towards)
	var box := _models[model].mesh.get_aabb()
	var gap := _style.wall_gap if from_behind else _style.house_gap
	var point := edge + towards * (box.end.z * scale + gap * _grid.hex_size) if from_behind \
			else edge + towards * (box.position.z * scale - gap * _grid.hex_size)
	var hex := _hex_at(point)
	if _houses_on.get(hex, 0) >= _style.houses_per_hex or not _place(model, point, scale, turn, _style.house_gap):
		return 0.0
	_houses_on[hex] = _houses_on.get(hex, 0) + 1
	return box.size.x * scale


func _scatter_props(hex: Vector2i) -> void:
	var first := _style.houses.size() + _style.sights.size()
	var choices := range(first, first + _style.props.size())
	if choices.is_empty():
		return
	for i in _style.props_per_hex:
		for attempt in PROP_TRIES:
			var point := _middle_of(hex) + Vector2.from_angle(_rng.randf() * TAU) \
					* sqrt(_rng.randf()) * 0.9 * _grid.hex_size
			var scale := _style.house_scale * _grid.hex_size * _rng.randf_range(0.85, 1.15)
			if _hex_at(point) == hex and _place(choices[_pick(choices)], point, scale, _rng.randf() * TAU, 0.02):
				break


## Index into `choices` of one of those models, by their weights.
func _pick(choices: Array) -> int:
	var total := 0.0
	for model: int in choices:
		total += _models[model].weight
	var left := _rng.randf() * total
	for i in choices.size():
		left -= _models[choices[i]].weight
		if left < 0.0:
			return i
	return choices.size() - 1


## Places it if its footprint, and `gap` round it, is free.
func _place(model: int, point: Vector2, scale: float, turn: float, gap: float) -> bool:
	var outline := _footprint(_models[model].mesh.get_aabb(), point, scale, turn, 0.0)
	var level := _grid.get_height(_hex_at(point))
	for corner in outline:
		var hex := _hex_at(corner)
		if not _cells.has(hex) or _grid.get_height(hex) != level or _is_by_wall(corner, hex):
			return false
	var around := Plot.new(_footprint(_models[model].mesh.get_aabb(), point, scale, turn, gap * _grid.hex_size))
	for square in _squares_of(around):
		for plot: Plot in _plots.get(square, []):
			if plot.middle.distance_to(around.middle) < plot.reach + around.reach \
					and not Geometry2D.intersect_polygons(plot.outline, around.outline).is_empty():
				return false
	_take(Plot.new(outline))
	_add(model, point, scale, turn)
	return true


func _add(model: int, point: Vector2, scale: float, turn: float) -> void:
	var item := Item.new()
	item.model = model
	item.point = point
	item.scale = scale
	item.turn = turn
	items.get_or_add(_hex_at(point), []).append(item)


func _take_circle(middle: Vector2, radius: float) -> void:
	var outline := PackedVector2Array()
	for k in 12:
		outline.append(middle + Vector2.from_angle(k * TAU / 12.0) * radius)
	_take(Plot.new(outline))


func _take(plot: Plot) -> void:
	for square in _squares_of(plot):
		_plots.get_or_add(square, []).append(plot)


func _squares_of(plot: Plot) -> Array[Vector2i]:
	var size := SQUARE * _grid.hex_size
	var low := Vector2i(((plot.middle - Vector2.ONE * plot.reach) / size).floor())
	var high := Vector2i(((plot.middle + Vector2.ONE * plot.reach) / size).floor())
	var squares: Array[Vector2i] = []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			squares.append(Vector2i(x, y))
	return squares


## Whether `point`, on `hex`, is closer than wall_gap to the wall.
func _is_by_wall(point: Vector2, hex: Vector2i) -> bool:
	var corners := _grid.corners_2d(hex)
	for k in 6:
		if not _cells.has(hex + HexGrid.DIRECTIONS[k]):
			var nearest := Geometry2D.get_closest_point_to_segment(point, corners[k], corners[(k + 1) % 6])
			if nearest.distance_to(point) < _style.wall_gap * _grid.hex_size * 0.95:
				return true
	return false


func _is_level(point: Vector2, radius: float) -> bool:
	var level := _grid.get_height(_hex_at(point))
	for k in 6:
		if _grid.get_height(_hex_at(point + Vector2.from_angle(k * TAU / 6.0) * radius)) != level:
			return false
	return true


func _middle_of(hex: Vector2i) -> Vector2:
	var spot := _grid.axial_to_world(hex)
	return Vector2(spot.x, spot.z)


func _hex_at(point: Vector2) -> Vector2i:
	return _grid.world_to_axial(Vector3(point.x, 0.0, point.y))


## The turn round Y that has -Z look along `direction`.
static func _turn_to(direction: Vector2) -> float:
	return atan2(-direction.x, -direction.y)


## The corners of `box` seen from above, standing at `point`, with `gap` round it.
static func _footprint(box: AABB, point: Vector2, scale: float, turn: float, gap: float) -> PackedVector2Array:
	var low := Vector2(box.position.x, box.position.z) * scale - Vector2.ONE * gap
	var high := Vector2(box.end.x, box.end.z) * scale + Vector2.ONE * gap
	var outline := PackedVector2Array()
	for corner: Vector2 in [low, Vector2(high.x, low.y), high, Vector2(low.x, high.y)]:
		# Round Y the other way than Vector2.rotated(), as Z is its Y here.
		outline.append(point + corner.rotated(-turn))
	return outline
