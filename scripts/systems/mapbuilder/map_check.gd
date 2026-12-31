class_name MapCheck
extends RefCounted

const LITTLE_ROOM := 60


class Problem:
	var text: String
	var hex: Vector2i
	var is_serious: bool

	func _init(p_text: String, p_hex: Vector2i, p_is_serious: bool) -> void:
		text = p_text
		hex = p_hex
		is_serious = p_is_serious


var problems: Array[Problem] = []

var _data: HexMapData
var _regions: Array[HexFeature] = []
var _sites: Array[MapSite] = []
var _landmarks: Dictionary[Vector2i, HexFeature] = {}
var _camp_spots: Array[Vector2i] = []
var _level_count := 0
var _cliff_levels := 0
var _flooded_level := 0
var _field: HexField
var _levels := PackedInt32Array()
var _land := PackedByteArray()
var _on_foot: HexField.Ways
var _somehow: HexField.Ways


func _init(map: MapGenerator, flooded_level: int = 0) -> void:
	_data = map.map_data.copy()
	_regions = map.regions.duplicate()
	_sites = map.sites.duplicate()
	_landmarks = map.landmarks.duplicate()
	_camp_spots = map.camp_spots.duplicate()
	_level_count = map.level_count
	_cliff_levels = map.cliff_levels
	_flooded_level = flooded_level


func run() -> void:
	_look()
	var together := _together()
	problems = together.filter(func(problem: Problem) -> bool: return problem.is_serious)
	problems.append_array(together.filter(func(problem: Problem) -> bool: return not problem.is_serious))


func _look() -> void:
	_field = HexField.new(_data.width, _data.height)
	_levels.resize(_field.count)
	for cell in _field.count:
		_levels[cell] = _data.levels[cell]
	if not _find_ways():
		_add("There is no land yet.", HexGrid.NO_HEX, true)
		return
	_check_land()
	_check_places()


func _find_ways() -> bool:
	_land.resize(_field.count)
	var costs := PackedFloat32Array()
	costs.resize(_field.count)
	for cell in _field.count:
		var painted := _data.regions[cell]
		var region := _regions[painted - 1] if painted > 0 and painted <= _regions.size() else null
		var is_barrier := _levels[cell] > 0 and region != null \
				and (region.is_barrier or region.ground == HexFeature.Ground.WATER)
		_land[cell] = int(_levels[cell] > 0 and not is_barrier)
		costs[cell] = 1.0
	var mainland := PackedInt32Array()
	var seen := PackedByteArray()
	seen.resize(_field.count)
	for start in _field.count:
		if _land[start] == 0 or seen[start] != 0:
			continue
		var stretch := _stretch_from(start, seen)
		if stretch.size() > mainland.size():
			mainland = stretch
	if mainland.is_empty():
		return false
	_on_foot = _field.walk(PackedInt32Array([mainland[0]]), _land, _levels, _cliff_levels)
	_somehow = _field.ways(mainland, costs)
	return true


func _stretch_from(start: int, seen: PackedByteArray) -> PackedInt32Array:
	var stretch := PackedInt32Array([start])
	seen[start] = 1
	var done := 0
	while done < stretch.size():
		var cell := stretch[done]
		done += 1
		for next in _field.around(cell):
			if _land[next] != 0 and seen[next] == 0 and absi(_levels[next] - _levels[cell]) < _cliff_levels:
				seen[next] = 1
				stretch.append(next)
	return stretch


func _check_land() -> void:
	var room := 0
	for cell in _field.count:
		if _on_foot.reaches(cell) and _data.features[cell] == 0:
			room += 1
	if room < LITTLE_ROOM:
		_add("There is hardly any room for road and towers (%d free hexes)." % room, HexGrid.NO_HEX, false)
	for cell in _field.count:
		if _levels[cell] > 0 and _field.is_border(cell, 1):
			_add("Land runs off the edge of the map.", _field.hexes[cell], false)
			break
	for cell in _field.count:
		if _levels[cell] > _level_count:
			_add("Some land is higher than this kind of land goes (%d) and gets cut off." % _level_count,
					_field.hexes[cell], false)
			break


func _check_places() -> void:
	var capitals := _sites.filter(func(site: MapSite) -> bool: return site.is_capital())
	if capitals.is_empty():
		_add("There is no capital, so the island can't be won.", HexGrid.NO_HEX, true)
	if capitals.size() == _sites.size() and not capitals.is_empty():
		_add("There are no settlements, so there is no income on the way.", HexGrid.NO_HEX, false)
	if _camp_spots.is_empty():
		_add("There are no camp spots, so the camp can stand anywhere, even next to a chest.", HexGrid.NO_HEX, false)
	for hex in _camp_spots:
		if not _is_start(_field.index(hex)):
			_add("No road can leave this camp spot.", hex, true)
		elif _flooded_level > 0 and _levels[_field.index(hex)] <= _flooded_level:
			_add("A camp spot goes under water at high tide.", hex, false)
	for site in _sites:
		_check_place("The capital" if site.is_capital() else "A settlement", site.cells)
	for hex in _landmarks:
		var around: Array[Vector2i] = [hex]
		_check_place("The %s" % _landmarks[hex].display_name.to_lower(), around)


func _is_start(cell: int) -> bool:
	for next in _field.around(cell):
		if _land[next] != 0 and absi(_levels[next] - _levels[cell]) < _cliff_levels \
				and (_data.features[next] == 0 or _camp_spots.has(_field.hexes[next])):
			return _land[cell] != 0
	return false


func _check_place(what: String, cells: Array[Vector2i]) -> void:
	var on_foot := false
	var somehow := false
	for hex in cells:
		for next in _field.around(_field.index(hex)):
			if cells.has(_field.hexes[next]):
				continue
			on_foot = on_foot or _on_foot.reaches(next)
			somehow = somehow or _somehow.reaches(next)
	if not somehow:
		_add("%s can't be reached by any road." % what, cells[0], true)
	elif not on_foot:
		_add("%s is only reached with a bridge or a ladder." % what, cells[0], false)
	if _flooded_level > 0 and cells.any(func(hex: Vector2i) -> bool:
			return _levels[_field.index(hex)] <= _flooded_level):
		_add("%s goes under water at high tide." % what, cells[0], false)


func _together() -> Array[Problem]:
	var counts: Dictionary[String, int] = {}
	for problem in problems:
		counts[problem.text] = counts.get(problem.text, 0) + 1
	var found: Array[Problem] = []
	for problem in problems:
		var count: int = counts[problem.text]
		if count == 0:
			continue
		counts[problem.text] = 0
		found.append(problem if count == 1 else Problem.new("%s (%d times)" % [problem.text.trim_suffix("."), count],
				problem.hex, problem.is_serious))
	return found


func _add(text: String, hex: Vector2i, is_serious: bool) -> void:
	problems.append(Problem.new(text, hex, is_serious))
