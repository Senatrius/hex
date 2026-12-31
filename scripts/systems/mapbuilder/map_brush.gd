@tool
class_name MapBrush
extends RefCounted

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
const MAX_SLOPE_REACH := 40
const SLOPE_NOISE_HEXES := 2.5

var mode := Mode.SET
var level := 1
var size := 2
var steepness := 1.0
var roughness := 0.5
var feature := 0
var region := 0

var data: HexMapData
var top := 1

var _stroke: MapStroke
var _last := HexGrid.NO_HEX
var _flatten_level := 0
var _grid := HexGrid.new(1.0)
var _noise := _make_noise()


static func is_sloped(any_mode: Mode) -> bool:
	return any_mode == Mode.MOUNTAIN or any_mode == Mode.VALLEY


static func uses_level(any_mode: Mode) -> bool:
	return any_mode == Mode.SET or is_sloped(any_mode)


func use(p_data: HexMapData, p_top: int) -> void:
	data = p_data
	top = p_top
	_stroke = null


func clears_features() -> bool:
	return mode == Mode.FEATURE and feature == 0


func is_painting() -> bool:
	return _stroke != null


func cells(centre: Vector2i) -> Array[Vector2i]:
	return _cells_within(centre, size - 1)


func begin(centre: Vector2i) -> void:
	if data == null or not _has(centre):
		return
	_stroke = MapStroke.new(data)
	_last = HexGrid.NO_HEX
	_flatten_level = _level(centre)
	move_to(centre)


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


func finish() -> MapStroke:
	var done := _stroke
	_stroke = null
	if done == null:
		return null
	done.close()
	return null if done.is_empty() else done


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
	var drowned_features := {}
	var drowned_regions := {}
	for index: int in changes:
		if changes[index] == 0:
			_set_feature(drowned_features, index, 0)
			_set_region(drowned_regions, index, 0)
	data.set_levels(changes)
	data.set_features(drowned_features)
	data.set_regions(drowned_regions)


func _level_changes(centre: Vector2i) -> Dictionary:
	var changes := {}
	match mode:
		Mode.SET, Mode.FLATTEN:
			for hex in cells(centre):
				_change(changes, hex, level if mode == Mode.SET else _flatten_level)
		Mode.RAISE, Mode.LOWER:
			var step := 1 if mode == Mode.RAISE else -1
			for hex in cells(centre):
				if not _stroke.levels_before.has(_index(hex)):
					_change(changes, hex, _level(hex) + step)
		Mode.SMOOTH:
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


func _slope(changes: Dictionary, centre: Vector2i) -> void:
	var flat := size - 1
	var reach := flat + ceili(top / steepness + roughness * SLOPE_NOISE_HEXES)
	for hex in _cells_within(centre, mini(reach, MAX_SLOPE_REACH)):
		var away := float(maxi(HexGrid.distance(hex, centre) - flat, 0))
		var wobble := roughness * SLOPE_NOISE_HEXES * _noise_at(hex)
		away = maxf(away + wobble * minf(away * 0.5, 1.0), 0.0)
		var drop := floori(away * steepness)
		if mode == Mode.MOUNTAIN and level - drop > _level(hex):
			_change(changes, hex, level - drop)
		elif mode == Mode.VALLEY and level + drop < _level(hex):
			_change(changes, hex, level + drop)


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


func _noise_at(hex: Vector2i) -> float:
	var at := _grid.axial_to_world(hex)
	return clampf(_noise.get_noise_2d(at.x, at.z) * 1.6, -1.0, 1.0)


static func _make_noise() -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.07
	noise.fractal_octaves = 2
	return noise
