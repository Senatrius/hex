class_name MapMaker
extends RefCounted
## Makes a whole map from a MapRecipe, a size and a seed: the same three always
## give the same map. LandShaper makes the land; this makes it a place to play
## on, as one would by hand: valleys joined by passes, settlements and
## capitals far apart on flat ground, chests and landmarks between them, and
## what grows where.
##
## It only works on plain data, so it can run on a worker thread.

## A step this high is a cliff: no road goes up it without a ladder.
const CLIFF := 3

## The Map's features and regions, by the numbers they are painted with.
const SETTLEMENT := 1
const CHEST := 2
const CAPITAL := 3
const TOLL_BOOTH := 4
const GROVE := 5
const LOOSE_CLIFF := 6
const WATCHTOWER := 9
const FOREST := 1
const ROCKS := 2
const DEEP_SNOW := 4
const LAVA := 5

## Valleys smaller than this are left as they are.
const SMALLEST_VALLEY := 14
## Lands cut off by the sea have places on them from this size on.
const SMALLEST_LAND := 60
## Lands further than this many hexes of water from the rest have none.
const WIDEST_STRAIT := 6
const CAPITAL_CELLS := 12
## A map that comes out unfit is made again, a bit differently, this often.
const TRIES := 12

var field: HexField
var recipe: MapRecipe
var levels: PackedInt32Array
var regions: PackedByteArray
var features := PackedByteArray()

var _moisture: PackedFloat32Array
var _shaper: LandShaper
var _dice := RandomNumberGenerator.new()
## Where roads can come without ladders, on every land big enough.
var _open := PackedByteArray()


## A map of `size` by `size` hexes with `capitals` capitals.
static func make(recipe: MapRecipe, size: int, capitals: int, map_seed: int) -> HexMapData:
	var field := HexField.new(size, size)
	var maker: MapMaker
	for turn in TRIES:
		maker = MapMaker.new(field, recipe, hash([map_seed, turn]))
		if maker._run(capitals):
			break
	return maker._to_data()


func _init(p_field: HexField, p_recipe: MapRecipe, p_seed: int) -> void:
	field = p_field
	recipe = p_recipe
	_shaper = LandShaper.new(field, recipe, p_seed)
	# Its own dice: changing how the land is made doesn't shuffle the rest.
	_dice.seed = hash([p_seed, "places"])
	features.resize(field.count)


## Returns whether the map is fit to play on.
func _run(capitals: int) -> bool:
	_shaper.shape()
	levels = _shaper.levels
	regions = _shaper.regions
	_moisture = _shaper.moisture
	_join_valleys()
	_cut_shortcuts()
	_find_open()
	var towns := maxi(roundi(float(_shaper.land_count()) / recipe.land_per_town), capitals)
	var is_fit := _place_towns(capitals, towns)
	_place_finds()
	_grow_cover()
	return is_fit


func _to_data() -> HexMapData:
	var data := HexMapData.new()
	data.width = field.width
	data.height = field.height
	for cell in field.count:
		data.levels[cell] = levels[cell]
	data.features = features
	data.regions = regions
	return data


func _is_valley(cell: int) -> bool:
	return levels[cell] > 0 and levels[cell] <= LandShaper.VALLEY_TOP and regions[cell] != LAVA


## Valleys a road can go all over without ladders, the biggest first, as each
## cell's number in that order (-1: in none). Returns how big each is.
func _find_valleys(into: PackedInt32Array) -> PackedInt32Array:
	var mask := _valley_mask()
	var found: Array[PackedInt32Array] = []
	into.resize(field.count)
	into.fill(-1)
	var seen := PackedByteArray()
	seen.resize(field.count)
	for start in field.count:
		if mask[start] == 0 or seen[start] != 0:
			continue
		seen[start] = 1
		var group := PackedInt32Array([start])
		var i := 0
		while i < group.size():
			var cell := group[i]
			i += 1
			for k in 6:
				var next := field.near[cell * 6 + k]
				if next != HexField.NONE and mask[next] != 0 and seen[next] == 0 \
						and absi(levels[next] - levels[cell]) < CLIFF:
					seen[next] = 1
					group.append(next)
		found.append(group)
	found.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	var sizes := PackedInt32Array()
	for i in found.size():
		sizes.append(found[i].size())
		for cell in found[i]:
			into[cell] = i
	return sizes


func _valley_mask() -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(field.count)
	for cell in field.count:
		mask[cell] = int(_is_valley(cell))
	return mask


## Cuts a way from every valley and plateau to a bigger one on the same land.
func _join_valleys() -> void:
	var left_alone: Dictionary[int, bool] = {}
	for turn in 40:
		var valley := PackedInt32Array()
		var sizes := _find_valleys(valley)
		# The smallest one that isn't joined yet, so passes add up to a net
		# rather than all leading to the biggest.
		var chosen := -1
		for i in range(sizes.size() - 1, 0, -1):
			if sizes[i] >= SMALLEST_VALLEY and not left_alone.has(valley.find(i)):
				chosen = i
				break
		if chosen < 0:
			return
		var first := valley.find(chosen)
		var from := PackedInt32Array()
		for cell in field.count:
			if valley[cell] == chosen:
				from.append(cell)
		var ways := field.ways(from, _digging_costs())
		var best := HexField.NONE
		for cell in field.count:
			if valley[cell] >= 0 and valley[cell] != chosen and sizes[valley[cell]] >= SMALLEST_VALLEY \
					and ways.reaches(cell) and (best == HexField.NONE or ways.cost[cell] < ways.cost[best]):
				best = cell
		if best == HexField.NONE:
			left_alone[first] = true
			continue
		_dig(ways.path(best))
		# Whatever came of it, not this one again.
		left_alone[first] = true


## What digging through each cell costs, looking for a short way that takes
## little digging. Not through water or lava.
func _digging_costs() -> PackedFloat32Array:
	var costs := PackedFloat32Array()
	costs.resize(field.count)
	for cell in field.count:
		if levels[cell] == 0 or regions[cell] == LAVA:
			costs[cell] = -1.0
		else:
			costs[cell] = 1.0 + maxf(levels[cell] - LandShaper.VALLEY_TOP, 0.0) * 0.2
	return costs


## Makes `path`, from one valley to another, one gentle slope two hexes wide.
func _dig(path: PackedInt32Array) -> void:
	# Between neighbours there is no room for a slope: it starts further back.
	while path.size() < 4 + absi(levels[path[0]] - levels[path[-1]]) / 2:
		var before := path.size()
		_lengthen(path, true)
		_lengthen(path, false)
		if path.size() == before:
			break
	var from := levels[path[0]]
	var to := levels[path[-1]]
	for i in path.size():
		var level := clampi(roundi(lerpf(from, to, float(i) / (path.size() - 1))), 1, LandShaper.VALLEY_TOP)
		levels[path[i]] = level
		if i == 0 or i == path.size() - 1:
			continue
		# One hex beside it goes along.
		for k in 2:
			var side := field.near[path[i] * 6 + k]
			if side != HexField.NONE and levels[side] > 0 and regions[side] != LAVA \
					and not path.has(side) and absi(levels[side] - level) >= CLIFF:
				levels[side] = level
				break


## Goes one hex on from the end of `path`, away from it, staying on level ground.
func _lengthen(path: PackedInt32Array, at_start: bool) -> void:
	var end := path[0] if at_start else path[-1]
	var other_end := path[-1] if at_start else path[0]
	for next in field.around(end):
		if _is_valley(next) and not path.has(next) and absi(levels[next] - levels[end]) < CLIFF \
				and field.distance(next, other_end) > field.distance(end, other_end):
			if at_start:
				path.insert(0, next)
			else:
				path.append(next)
			return


## More passes where two spots lie close but a long walk apart: ways round
## make a map worth planning on.
func _cut_shortcuts() -> void:
	var wanted := maxi(roundi(field.count / 900.0), 2)
	for turn in wanted * 3:
		if wanted == 0:
			return
		var start := _dice.randi() % field.count
		if not _is_valley(start):
			continue
		var walk := field.walk(PackedInt32Array([start]), _valley_mask(), levels, CLIFF)
		var best := HexField.NONE
		var most := 14.0
		for cell in field.disc(start, 8):
			var straight := field.distance(cell, start)
			if straight >= 3 and walk.reaches(cell) and walk.cost[cell] - straight * 2.0 > most:
				most = walk.cost[cell] - straight * 2.0
				best = cell
		if best == HexField.NONE:
			continue
		var ways := field.ways(PackedInt32Array([start]), _digging_costs())
		if ways.reaches(best) and ways.cost[best] < 20.0:
			_dig(ways.path(best))
			wanted -= 1


## The biggest valley, and those big enough that a bridge or ladder reaches
## from it or from one of the others.
func _find_open() -> void:
	_open.resize(field.count)
	var valley := PackedInt32Array()
	var sizes := _find_valleys(valley)
	var cells: Array[PackedInt32Array] = []
	for size in sizes:
		if size < SMALLEST_LAND and not cells.is_empty():
			break
		cells.append(PackedInt32Array())
	for cell in field.count:
		if valley[cell] >= 0 and valley[cell] < cells.size():
			cells[valley[cell]].append(cell)
	var steps := PackedFloat32Array()
	steps.resize(field.count)
	steps.fill(1.0)
	var reached := PackedInt32Array(cells.pop_front())
	var found := true
	while found:
		found = false
		var ways := field.ways(reached, steps)
		for group: PackedInt32Array in cells.duplicate():
			var is_near := false
			for cell in group:
				is_near = is_near or ways.cost[cell] <= WIDEST_STRAIT + 1
			if is_near:
				cells.erase(group)
				reached.append_array(group)
				found = true
	for cell in reached:
		_open[cell] = 1


## Capitals first, as far from each other as they can be, then settlements
## wherever it is furthest from all others. Returns whether there was room.
func _place_towns(capitals: int, settlements: int) -> bool:
	var taken := PackedInt32Array()
	# Not a town yet, but it keeps the first capital off the middle.
	var start := _furthest(PackedInt32Array([field.index(HexGrid.offset_to_axial(field.width / 2, field.height / 2))]), 2, 0.4)
	for i in capitals + settlements:
		var is_capital := i < capitals
		var reach := 2 if is_capital else 1
		var spot := start if i == 0 else _furthest(taken, reach, 0.12)
		if spot == HexField.NONE:
			return false
		if i > 0 and _nearest(spot, taken) < (12 if is_capital else 7):
			return not is_capital and i >= capitals * 2
		taken.append(spot)
		var ground := field.disc(spot, reach)
		var cells := CAPITAL_CELLS if is_capital else _dice.randi_range(3, 5)
		var level := clampi(levels[spot], 2, LandShaper.VALLEY_TOP)
		for k in ground.size():
			levels[ground[k]] = level
			regions[ground[k]] = 0
		# The disc comes middle first, so what is left out lies at its edge.
		for cell in _by_distance(ground, spot).slice(0, cells):
			features[cell] = CAPITAL if is_capital else SETTLEMENT
	return true


func _by_distance(cells: PackedInt32Array, from: int) -> Array:
	var sorted := Array(cells)
	sorted.sort_custom(func(a: int, b: int) -> bool:
		var to_a := field.distance(a, from)
		var to_b := field.distance(b, from)
		return to_a < to_b or (to_a == to_b and a < b))
	return sorted


## The spot with level ground `reach` round it that is furthest from `others`.
## `luck` is how much chance has a say, as a part of the distance.
func _furthest(others: PackedInt32Array, reach: int, luck: float) -> int:
	var best := HexField.NONE
	var most := -INF
	for cell in field.count:
		if _open[cell] == 0 or field.is_border(cell, reach + 2):
			continue
		var worth := _nearest(cell, others) * (1.0 + _dice.randf() * luck)
		if worth > most and _is_level(cell, reach):
			most = worth
			best = cell
	return best


func _nearest(cell: int, others: PackedInt32Array) -> int:
	var least := field.count
	for other in others:
		least = mini(least, field.distance(cell, other))
	return least


## Whether it is open ground without big steps `reach` round `cell`, with no
## place on it yet.
func _is_level(cell: int, reach: int) -> bool:
	for other in field.disc(cell, reach):
		if _open[other] == 0 or features[other] != 0 or absi(levels[other] - levels[cell]) > 1:
			return false
	return true


## Chests and landmarks, taking turns, each where it is furthest from
## everything so far among a good number of spots, and where it makes sense.
func _place_finds() -> void:
	var land := _shaper.land_count()
	var chests := maxi(roundi(float(land) / recipe.land_per_chest), 2)
	var landmarks := maxi(roundi(float(land) / recipe.land_per_landmark), 2) if not recipe.landmarks.is_empty() else 0
	var first := _dice.randi()
	var finds := PackedInt32Array()
	for i in landmarks:
		finds.append(recipe.landmarks[(first + i) % recipe.landmarks.size()])
	for i in chests:
		finds.insert(mini(i * 3, finds.size()), CHEST)
	var taken := PackedInt32Array()
	var spots := PackedInt32Array()
	for cell in field.count:
		if features[cell] != 0:
			taken.append(cell)
		elif _open[cell] != 0 and not field.is_border(cell, 2):
			spots.append(cell)
	if spots.is_empty():
		return
	for find in finds:
		var best := HexField.NONE
		var most := 3.5
		for i in 160:
			var cell := spots[_dice.randi() % spots.size()]
			if not _is_level(cell, 1):
				continue
			var near := _nearest(cell, taken)
			if near < 4:
				continue
			var worth := minf(near, 14.0) + _fitness(find, cell)
			if worth > most:
				most = worth
				best = cell
		if best != HexField.NONE:
			features[best] = find
			taken.append(best)


## How well `find` suits `cell`, in hexes of distance it is worth.
func _fitness(find: int, cell: int) -> float:
	match find:
		LOOSE_CLIFF, WATCHTOWER:
			var high := 0
			for other in field.disc(cell, 2):
				high = maxi(high, levels[other] - levels[cell])
			return 6.0 if high >= CLIFF else 0.0
		GROVE:
			return _moisture[cell] * 6.0
		TOLL_BOOTH:
			# In a narrow place.
			var closed := 0
			for other in field.disc(cell, 3):
				closed += 1 - _open[other]
			return minf(closed, 14.0) * 0.5
	return 0.0


## Rocks on the mountains and scattered over the valleys, woods where it is
## wet, deep snow in hollows.
func _grow_cover() -> void:
	var patches := _shaper.noise(7.0)
	var stones := _shaper.noise(4.0)
	var drifts := _shaper.noise(8.0)
	var valley := PackedInt32Array()
	var wood := PackedFloat32Array()
	var stone := PackedFloat32Array()
	var drift := PackedFloat32Array()
	for values: PackedFloat32Array in [wood, stone, drift]:
		values.resize(field.count)
	var free := PackedByteArray()
	free.resize(field.count)
	for cell in field.count:
		if levels[cell] == 0 or regions[cell] != 0 or features[cell] != 0:
			continue
		var is_beside := false
		for other in field.around(cell):
			is_beside = is_beside or features[other] != 0
		if is_beside:
			continue
		if levels[cell] > LandShaper.VALLEY_TOP:
			regions[cell] = ROCKS
			continue
		free[cell] = 1
		valley.append(cell)
		var at := field.at[cell]
		wood[cell] = patches.get_noise_2dv(at) + _moisture[cell] * 0.9
		stone[cell] = stones.get_noise_2dv(at)
		drift[cell] = drifts.get_noise_2dv(at) - levels[cell] * 0.04
	var woods_from := LandShaper.top_share(wood, valley, recipe.woods)
	var rocks_from := LandShaper.top_share(stone, valley, recipe.rocks)
	var snow_from := LandShaper.top_share(drift, valley, recipe.deep_snow)
	for cell in valley:
		if stone[cell] > rocks_from:
			regions[cell] = ROCKS
		elif drift[cell] > snow_from:
			regions[cell] = DEEP_SNOW
		elif wood[cell] > woods_from:
			regions[cell] = FOREST
	# Specks look like mistakes.
	for kind: int in [ROCKS, DEEP_SNOW, FOREST]:
		var mask := PackedByteArray()
		mask.resize(field.count)
		for cell in valley:
			mask[cell] = int(regions[cell] == kind)
		for group in field.groups(mask):
			if group.size() < 3:
				for cell in group:
					regions[cell] = 0
