@tool
class_name MapBrush
extends RefCounted
## Paints a HexMapData: every tool of the map builder in the game and of the
## Hex Map Painter in the editor. Whoever uses it says where a stroke goes and
## keeps the MapStroke it gives back; the map data tells everyone what changed.

enum Mode { SET, RAISE, LOWER, FLATTEN, SMOOTH, MOUNTAIN, VALLEY, ERODE, FEATURE, REGION }

const MODE_NAMES: Dictionary[Mode, String] = {
	Mode.SET: "Set level",
	Mode.RAISE: "Raise",
	Mode.LOWER: "Lower",
	Mode.FLATTEN: "Flatten",
	Mode.SMOOTH: "Smooth",
	Mode.MOUNTAIN: "Mountain",
	Mode.VALLEY: "Valley",
	Mode.ERODE: "Erode",
	Mode.FEATURE: "Feature",
	Mode.REGION: "Region",
}
## What each tool does, for whoever paints.
const MODE_HELP: Dictionary[Mode, String] = {
	Mode.SET: "Sets every hex under the brush to Level.",
	Mode.RAISE: "Raises every hex under the brush by 1, once per stroke.",
	Mode.LOWER: "Lowers every hex under the brush by 1, once per stroke.",
	Mode.FLATTEN: "Sets hexes to the level of the hex the stroke started on.",
	Mode.SMOOTH: "Evens out each hex towards its neighbours. Drag over an area to soften it.",
	Mode.MOUNTAIN: "Raises the brush to Level with slopes all around it, never lowering anything. Drag for a ridge.",
	Mode.VALLEY: "Lowers the brush to Level with slopes all around it, never raising anything. Drag for a valley or river bed.",
	Mode.ERODE: "Wears cliffs down: each cliff top under the brush gives one level to the hex below it. Drag over an area again to keep eroding.",
	Mode.FEATURE: "Paints the chosen feature (settlements, treasure, landmarks...) on hexes, or clears it with None. Leaves levels alone.",
	Mode.REGION: "Paints the chosen region (forest, rocks, deep snow...) on hexes, or clears it with None. Leaves levels alone.",
}
const MAX_SIZE := 12
## Furthest a Mountain or Valley slope reaches past the brush, in hexes.
const MAX_SLOPE_REACH := 40
## At full roughness, how many hexes further out or closer in a slope may
## run than a perfect cone.
const SLOPE_NOISE_HEXES := 2.5

var mode := Mode.SET
var level := 1
## 1 paints a single hex, 2 adds its neighbours, and so on.
var size := 2
## Mountain and Valley: levels the slope drops per hex away from the brush.
var steepness := 1.0
## Mountain and Valley: 0 gives perfect cones, 1 very uneven slopes.
var roughness := 0.5
## Feature: 0 for none, otherwise the map's features[feature - 1].
var feature := 0
## Region: 0 for none, otherwise the map's regions[region - 1].
var region := 0

var data: HexMapData
## The highest level it paints.
var top := 1

## The stroke being painted, or null.
var _stroke: MapStroke
## The brush's last hex in this stroke, to fill in hexes a fast drag skips.
var _last := HexGrid.NO_HEX
## Flatten: the level of the hex the stroke started on.
var _flatten_level := 0
## Only to know where hexes lie.
var _grid := HexGrid.new(1.0)
## Makes Mountain and Valley slopes uneven. Fixed, so painting the same thing
## twice gives the same result.
var _noise := _make_noise()


static func is_sloped(any_mode: Mode) -> bool:
	return any_mode == Mode.MOUNTAIN or any_mode == Mode.VALLEY


## Whether `any_mode` paints up or down to `level`.
static func uses_level(any_mode: Mode) -> bool:
	return any_mode == Mode.SET or is_sloped(any_mode)


## Paints `p_data` from now on, no higher than `p_top`.
func use(p_data: HexMapData, p_top: int) -> void:
	data = p_data
	top = p_top
	_stroke = null


## Whether it takes places (towns, landmarks) off the map.
func clears_features() -> bool:
	return mode == Mode.FEATURE and feature == 0


func is_painting() -> bool:
	return _stroke != null


## The hexes it covers around `centre`.
func cells(centre: Vector2i) -> Array[Vector2i]:
	return _cells_within(centre, size - 1)


func begin(centre: Vector2i) -> void:
	if data == null or not _has(centre):
		return
	_stroke = MapStroke.new(data)
	_last = HexGrid.NO_HEX
	_flatten_level = _level(centre)
	move_to(centre)


## Moves the stroke to `centre`, painting every hex on the way from the last
## one, so a fast drag leaves no gaps.
func move_to(centre: Vector2i) -> void:
	if _stroke == null or centre == _last or centre == HexGrid.NO_HEX:
		return
	var path: Array[Vector2i] = [centre]
	if _last != HexGrid.NO_HEX:
		path = HexGrid.line(_last, centre).slice(1)
	_last = centre
	for hex in path:
		match mode:
			Mode.FEATURE:
				_paint_features(hex)
			Mode.REGION:
				_paint_regions(hex)
			_:
				_paint_levels(hex)


## Ends the stroke. Returns what it changed, or null if nothing.
func finish() -> MapStroke:
	var done := _stroke
	_stroke = null
	if done == null:
		return null
	done.close()
	return null if done.is_empty() else done


## Water gets none.
func _paint_features(centre: Vector2i) -> void:
	var changes := {}
	for hex in cells(centre):
		_set_feature(changes, _index(hex), feature if _level(hex) > 0 else 0)
	data.set_features(changes)


func _paint_regions(centre: Vector2i) -> void:
	var changes := {}
	for hex in cells(centre):
		_set_region(changes, _index(hex), region if _level(hex) > 0 else 0)
	data.set_regions(changes)


func _paint_levels(centre: Vector2i) -> void:
	var changes := _level_changes(centre)
	# What sinks into the sea takes along what was painted on it.
	var drowned_features := {}
	var drowned_regions := {}
	for index: int in changes:
		if changes[index] == 0:
			_set_feature(drowned_features, index, 0)
			_set_region(drowned_regions, index, 0)
	data.set_levels(changes)
	data.set_features(drowned_features)
	data.set_regions(drowned_regions)


## The new level of every cell the brush changes at `centre`, by index.
func _level_changes(centre: Vector2i) -> Dictionary:
	var changes := {}
	match mode:
		Mode.SET, Mode.FLATTEN:
			for hex in cells(centre):
				_change(changes, hex, level if mode == Mode.SET else _flatten_level)
		Mode.RAISE, Mode.LOWER:
			var step := 1 if mode == Mode.RAISE else -1
			for hex in cells(centre):
				# Once per stroke, or going back over a hex would keep going.
				if not _stroke.levels_before.has(_index(hex)):
					_change(changes, hex, _level(hex) + step)
		Mode.SMOOTH:
			# Nothing is applied yet, so the result does not depend on the
			# order cells are visited in.
			for hex in cells(centre):
				var total := _level(hex)
				var count := 1
				for direction in HexGrid.DIRECTIONS:
					if _has(hex + direction):
						total += _level(hex + direction)
						count += 1
				_change(changes, hex, roundi(float(total) / count))
		Mode.MOUNTAIN, Mode.VALLEY:
			_slope(changes, centre)
		Mode.ERODE:
			_erode(changes, centre)
	return changes


## One pass of erosion (as in Catlike Coding's Hex Map, part 24): every cliff
## top under the brush, a hex with a neighbour two or more levels lower, moves
## one level down onto one of those neighbours. Material is moved, not lost.
## The highest hexes go first, and the neighbour is picked by position, so the
## same stroke always erodes the same way.
func _erode(changes: Dictionary, centre: Vector2i) -> void:
	var under := cells(centre)
	under.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _level_now(changes, a) > _level_now(changes, b))
	for hex in under:
		var now := _level_now(changes, hex)
		var lower: Array[Vector2i] = []
		for direction in HexGrid.DIRECTIONS:
			if _has(hex + direction) and _level_now(changes, hex + direction) <= now - 2:
				lower.append(hex + direction)
		if lower.is_empty():
			continue
		var target := lower[absi(hash(hex)) % lower.size()]
		_change(changes, hex, now - 1)
		_change(changes, target, _level_now(changes, target) + 1)


## A flat top (or floor) the size of the brush at Level, with slopes falling
## (or rising) steepness levels per hex until they meet the ground. Mountains
## only raise and valleys only lower, so overlapping strokes merge into
## ridges and valleys.
func _slope(changes: Dictionary, centre: Vector2i) -> void:
	var flat := size - 1
	# Far enough for a slope from the top level down to water, pushed out as
	# far as the noise can push it.
	var reach := flat + ceili(top / steepness + roughness * SLOPE_NOISE_HEXES)
	for hex in _cells_within(centre, mini(reach, MAX_SLOPE_REACH)):
		var away := float(maxi(HexGrid.distance(hex, centre) - flat, 0))
		# Noise pushes the slope out or pulls it in: spurs and gullies. It fades
		# in over the first two hexes, so the top always reaches Level.
		var wobble := roughness * SLOPE_NOISE_HEXES * _noise_at(hex)
		away = maxf(away + wobble * minf(away * 0.5, 1.0), 0.0)
		var drop := floori(away * steepness)
		if mode == Mode.MOUNTAIN and level - drop > _level(hex):
			_change(changes, hex, level - drop)
		elif mode == Mode.VALLEY and level + drop < _level(hex):
			_change(changes, hex, level + drop)


## Records `new_level` for `hex` in `changes`, and what it was before the
## stroke.
func _change(changes: Dictionary, hex: Vector2i, new_level: int) -> void:
	var index := _index(hex)
	if not _stroke.levels_before.has(index):
		_stroke.levels_before[index] = data.levels[index]
	changes[index] = clampi(new_level, 0, top)


func _set_feature(changes: Dictionary, index: int, value: int) -> void:
	if not _stroke.features_before.has(index):
		_stroke.features_before[index] = data.get_feature(index % data.width, index / data.width)
	changes[index] = value


func _set_region(changes: Dictionary, index: int, value: int) -> void:
	if not _stroke.regions_before.has(index):
		_stroke.regions_before[index] = data.get_region(index % data.width, index / data.width)
	changes[index] = value


## A hex's level, counting changes not applied yet.
func _level_now(changes: Dictionary, hex: Vector2i) -> int:
	return changes.get(_index(hex), _level(hex))


func _cells_within(centre: Vector2i, reach: int) -> Array[Vector2i]:
	if centre == HexGrid.NO_HEX or data == null:
		return []
	return HexGrid.within(centre, reach).filter(_has)


func _has(hex: Vector2i) -> bool:
	var offset := HexGrid.axial_to_offset(hex)
	return data.has_cell(offset.x, offset.y)


func _index(hex: Vector2i) -> int:
	var offset := HexGrid.axial_to_offset(hex)
	return data.index_of(offset.x, offset.y)


func _level(hex: Vector2i) -> int:
	return data.levels[_index(hex)]


## Between -1 and 1, changing smoothly over a few hexes.
func _noise_at(hex: Vector2i) -> float:
	var at := _grid.axial_to_world(hex)
	return clampf(_noise.get_noise_2d(at.x, at.z) * 1.6, -1.0, 1.0)


static func _make_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.07
	noise.fractal_octaves = 2
	return noise
