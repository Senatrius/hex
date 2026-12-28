class_name MapCheck
extends RefCounted
## Looks over a painted map for what would make it unplayable or probably isn't
## meant: places no road gets to, no capital, land cut off by the map's edge...
## It knows the rules of the road (see RoadNetwork), not whether a map is fun.

## Free land that can be walked to, below which there is hardly room to play.
const LITTLE_ROOM := 60


class Problem:
	var text: String
	## Where it is, or NO_HEX for the whole map.
	var hex: Vector2i
	## The map can't be played (through) like this. Otherwise it may be meant.
	var is_serious: bool

	func _init(p_text: String, p_hex: Vector2i, p_is_serious: bool) -> void:
		text = p_text
		hex = p_hex
		is_serious = p_is_serious


var problems: Array[Problem] = []

## The map as it was when the check began, so it can go on changing.
var _data: HexMapData
var _regions: Array[HexFeature] = []
var _sites: Array[MapSite] = []
var _landmarks: Dictionary[Vector2i, HexFeature] = {}
var _level_count := 0
var _cliff_levels := 0
var _flooded_level := 0
var _field: HexField
var _levels := PackedInt32Array()
## Cells the road's enemies can walk from the biggest stretch of land without
## ladders and bridges, and with them.
var _on_foot: HexField.Ways
var _somehow: HexField.Ways


## A check of the map `map` shows as it is now. Ground up to `flooded_level`
## goes under water now and then (0: none does).
func _init(map: MapGenerator, flooded_level: int = 0) -> void:
	_data = map.map_data.copy()
	_regions = map.regions.duplicate()
	_sites = map.sites.duplicate()
	_landmarks = map.landmarks.duplicate()
	_level_count = map.level_count
	_cliff_levels = map.cliff_levels
	_flooded_level = flooded_level


## Finds what is wrong with it. Takes a while on a big map; it can be done on
## another thread.
func run() -> void:
	_look()
	# The worst first.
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


## Finds the biggest stretch of land and where a road can go from it. Returns
## whether there is any land.
func _find_ways() -> bool:
	var land := PackedByteArray()
	land.resize(_field.count)
	var costs := PackedFloat32Array()
	costs.resize(_field.count)
	for cell in _field.count:
		var painted := _data.regions[cell]
		var region := _regions[painted - 1] if painted > 0 and painted <= _regions.size() else null
		var is_barrier := _levels[cell] > 0 and region != null and region.is_barrier
		land[cell] = int(_levels[cell] > 0 and not is_barrier)
		# Bridges go over water, ladders up cliffs; nothing goes over a barrier.
		costs[cell] = -1.0 if is_barrier else 1.0
	var mainland := PackedInt32Array()
	var seen := PackedByteArray()
	seen.resize(_field.count)
	for start in _field.count:
		if land[start] == 0 or seen[start] != 0:
			continue
		var stretch := _stretch_from(start, land, seen)
		if stretch.size() > mainland.size():
			mainland = stretch
	if mainland.is_empty():
		return false
	_on_foot = _field.walk(PackedInt32Array([mainland[0]]), land, _levels, _cliff_levels)
	_somehow = _field.ways(mainland, costs)
	return true


## The land that can be walked to from `start`; marks it in `seen`.
func _stretch_from(start: int, land: PackedByteArray, seen: PackedByteArray) -> PackedInt32Array:
	var stretch := PackedInt32Array([start])
	seen[start] = 1
	var done := 0
	while done < stretch.size():
		var cell := stretch[done]
		done += 1
		for next in _field.around(cell):
			if land[next] != 0 and seen[next] == 0 and absi(_levels[next] - _levels[cell]) < _cliff_levels:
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
	for site in _sites:
		_check_place("The capital" if site.is_capital() else "A settlement", site.cells)
	for hex in _landmarks:
		var around: Array[Vector2i] = [hex]
		_check_place("The %s" % _landmarks[hex].display_name.to_lower(), around)


## Whether a road gets to `cells`, or past them.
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


## The problems, with those that say the same as one that counts them.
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
