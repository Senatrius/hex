class_name LandShaper
extends RefCounted
## The first half of making a map: the lie of the land. Follows the hex map
## tutorials of Catlike Coding where it can (land that comes up and goes down in
## chunks, a water cycle for where it is wet), but keeps the ground flat and in
## clear steps, since roads have to be planned on it.
##
## Everything is drawn from `dice`, so the same seed always gives the same map.

## The highest level that isn't mountain: roads and towns go there.
const VALLEY_TOP := 7
## How often the water cycle goes round. More changes little.
const CLIMATE_ROUNDS := 16

var field: HexField
var recipe: MapRecipe
var dice := RandomNumberGenerator.new()

## Per cell: its level (0 is water), and what is painted on it, by the Map's
## region numbers.
var levels := PackedInt32Array()
var regions := PackedByteArray()
## How wet each cell is, 0 to 1.
var moisture := PackedFloat32Array()

## How many more times each came up than it went down.
var _mass := PackedInt32Array()
## How far inside the waters land may come up in each cell is: 1 in the
## middle, 0 or less where there is always sea.
var _room := PackedFloat32Array()


func _init(p_field: HexField, p_recipe: MapRecipe, p_seed: int) -> void:
	field = p_field
	recipe = p_recipe
	dice.seed = p_seed
	levels.resize(field.count)
	regions.resize(field.count)
	moisture.resize(field.count)
	_mass.resize(field.count)
	_room.resize(field.count)


func shape() -> void:
	_mark_waters()
	_raise_land()
	_drop_specks()
	_lay_ground()
	_raise_ridges()
	var craters := _raise_volcanoes()
	_smooth_cliffs()
	_dig_lakes()
	_run_climate()
	_carve_rivers()
	for crater in craters:
		_pour_lava(crater)


func land_count() -> int:
	return field.count - levels.count(0)


## Steps to the nearest water from each cell (0 on water).
func coast_distance() -> PackedFloat32Array:
	var water := PackedInt32Array()
	var costs := PackedFloat32Array()
	costs.resize(field.count)
	costs.fill(1.0)
	for i in field.count:
		if levels[i] == 0:
			water.append(i)
	return field.ways(water, costs).cost


## Noise with its own seed. `size` is about how many hexes a patch of it is
## across.
func noise(size: float, octaves := 2) -> FastNoiseLite:
	var made := FastNoiseLite.new()
	made.seed = dice.randi() & 0x7fffffff
	# Cells are 1.73 apart in the field's units.
	made.frequency = 0.5 / (size * HexGrid.SQRT3)
	made.fractal_octaves = octaves
	return made


## The value that `share` of `cells` have more than, in `values`.
static func top_share(values: PackedFloat32Array, cells: PackedInt32Array, share: float) -> float:
	if cells.is_empty() or share <= 0.0:
		return INF
	var sorted := PackedFloat32Array()
	for cell in cells:
		sorted.append(values[cell])
	sorted.sort()
	return sorted[clampi(floori(sorted.size() * (1.0 - share)), 0, sorted.size() - 1)]


## An oval turned any way with a wavy edge, so maps don't come out square.
func _mark_waters() -> void:
	var waves := noise(11.0)
	var ragged := noise(6.0)
	var turned := dice.randf() * PI
	var slim := dice.randf_range(1.0, recipe.longest)
	var half := Vector2(field.height * 1.5, field.width * HexGrid.SQRT3) * 0.5
	for cell in field.count:
		var at := field.at[cell]
		var part := (at / half).rotated(turned)
		part.y *= slim
		# Between a circle and a square, to use the corners a little.
		var out := pow(pow(absf(part.x), 2.6) + pow(absf(part.y), 2.6), 1.0 / 2.6)
		_room[cell] = 1.0 - out + waves.get_noise_2dv(at) * recipe.wave
		# Ragged there too, where the map's edge would cut it off straight.
		var column := cell % field.width
		@warning_ignore("integer_division")
		var row := cell / field.width
		var from_edge := mini(mini(column, field.width - 1 - column), mini(row, field.height - 1 - row))
		var edge := recipe.border + 3.0 + ragged.get_noise_2dv(at) * 8.0
		if from_edge < maxf(edge, recipe.border):
			_room[cell] = 0.0


## Brings chunks of land up out of the sea, and some down again, until there is
## enough of it.
func _raise_land() -> void:
	var starts := _split()
	var scale := field.count / 4096.0
	if starts.size() > 2:
		scale *= 0.5
	var left := roundi(recipe.land * field.count)
	var turn := 0
	for tries in 4000:
		if left <= 0:
			break
		var place: PackedInt32Array = starts[turn % starts.size()]
		turn += 1
		var size := roundi(dice.randi_range(recipe.chunk_least, maxi(recipe.chunk_most, recipe.chunk_least)) * scale)
		var is_sinking := dice.randf() < recipe.sinking
		for cell in _chunk(place[dice.randi() % place.size()], maxi(size, 6)):
			var was_land := _mass[cell] > 0
			_mass[cell] += -1 if is_sinking else 1
			if was_land != (_mass[cell] > 0):
				left += 1 if was_land else -1
			if left <= 0:
				break
	for cell in field.count:
		levels[cell] = 1 if _mass[cell] > 0 and not field.is_border(cell, 1) else 0


## Where chunks may start: one place, or several with sea between them.
func _split() -> Array[PackedInt32Array]:
	var roll := dice.randf() * (recipe.one_land + recipe.two_lands + recipe.isles)
	var parts := 1
	if roll >= recipe.one_land:
		parts = 2 if roll < recipe.one_land + recipe.two_lands else dice.randi_range(3, 5)
	# Directions from the middle, an even part of a turn from each other.
	var turned := dice.randf() * TAU
	var starts: Array[PackedInt32Array] = []
	for part in parts:
		starts.append(PackedInt32Array())
	var gap := minf(0.05 * field.width, 3.2) * HexGrid.SQRT3
	for cell in field.count:
		if _room[cell] < 0.16:
			continue
		if parts == 1:
			starts[0].append(cell)
			continue
		var part := floori(fposmod(field.at[cell].angle() - turned, TAU) / TAU * parts) % parts
		# Far enough from the lines between the parts.
		var own := turned + (part + 0.5) * TAU / parts
		var out := field.at[cell].rotated(-own)
		var half := PI / parts
		var from_line := out.x if parts == 2 else out.x * sin(half) - absf(out.y) * cos(half)
		if from_line > gap:
			starts[part].append(cell)
	return starts.filter(func(place: PackedInt32Array) -> bool: return not place.is_empty())


## `size` cells round `start`, nearest first, some a little late.
func _chunk(start: int, size: int) -> PackedInt32Array:
	var cells := PackedInt32Array()
	var seen: Dictionary[int, bool] = {start: true}
	var rings: Array[PackedInt32Array] = [PackedInt32Array([start])]
	var ring := 0
	while ring < rings.size() and cells.size() < size:
		var i := 0
		while i < rings[ring].size() and cells.size() < size:
			var cell := rings[ring][i]
			i += 1
			cells.append(cell)
			for k in 6:
				var next := field.near[cell * 6 + k]
				if next == HexField.NONE or seen.has(next) or _room[next] <= 0.0:
					continue
				seen[next] = true
				var late := field.distance(start, next) + (1 if dice.randf() < recipe.jitter else 0)
				while rings.size() <= maxi(late, ring):
					rings.append(PackedInt32Array())
				rings[maxi(late, ring)].append(next)
		ring += 1
	return cells


## Tiny rocks in the sea go, and so do puddles.
func _drop_specks() -> void:
	for wet: bool in [false, true]:
		var mask := PackedByteArray()
		mask.resize(field.count)
		for cell in field.count:
			mask[cell] = int((levels[cell] == 0) == wet)
		for group in field.groups(mask):
			if group.size() < (7 if wet else 12):
				for cell in group:
					levels[cell] = 1 if wet else 0


## Gently rolling ground with plateaus where most land came up.
func _lay_ground() -> void:
	var rolling := noise(9.0)
	var bluffs := noise(12.0)
	var lift := noise(8.0)
	var coast := coast_distance()
	var land := PackedInt32Array()
	var high := PackedFloat32Array()
	high.resize(field.count)
	for cell in field.count:
		if levels[cell] == 0:
			continue
		if coast[cell] >= 3.0:
			land.append(cell)
		var at := field.at[cell]
		high[cell] = _mass[cell] * 0.22 + lift.get_noise_2dv(at)
		var roll := rolling.get_noise_2dv(at)
		levels[cell] = 2 + int(roll > 0.0) + int(roll > 0.28)
		if coast[cell] <= 1.0 and bluffs.get_noise_2dv(at) < 0.25:
			levels[cell] = 2
	var from := top_share(high, land, recipe.plateaus)
	for cell in land:
		if high[cell] > from:
			levels[cell] = mini(levels[cell] + 3, VALLEY_TOP)


## Mountain ridges: the creases of a noise that is itself bent by another, so
## they wander.
func _raise_ridges() -> void:
	if recipe.ridges <= 0.0:
		return
	var creases := noise(recipe.ridge_spacing * 0.5, 3)
	creases.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var bend_x := noise(14.0)
	var bend_y := noise(14.0)
	var jag := noise(1.6, 1)
	var coast := coast_distance()
	var inland := PackedInt32Array()
	var crease := PackedFloat32Array()
	crease.resize(field.count)
	for cell in field.count:
		if coast[cell] < 3.0:
			continue
		inland.append(cell)
		var at := field.at[cell]
		at += Vector2(bend_x.get_noise_2dv(at), bend_y.get_noise_2dv(at)) * 9.0
		crease[cell] = creases.get_noise_2dv(at)
	var from := top_share(crease, inland, recipe.ridges)
	var top := top_share(crease, inland, 0.004)
	for cell in inland:
		if crease[cell] > from:
			var up := clampf(inverse_lerp(from, maxf(top, from + 0.01), crease[cell]), 0.0, 1.0)
			levels[cell] = clampi(roundi(lerpf(recipe.ridge_foot, recipe.ridge_top, up)
					+ jag.get_noise_2dv(field.at[cell]) * (recipe.ridge_top - recipe.ridge_foot) * 0.4),
					VALLEY_TOP + 1, recipe.ridge_top)


## Cones with a crater. Returns the craters' middles.
func _raise_volcanoes() -> PackedInt32Array:
	var craters := PackedInt32Array()
	if recipe.volcanoes == 0:
		return craters
	var coast := coast_distance()
	var wanted := maxi(roundi(recipe.volcanoes * field.count / 4096.0), 1)
	var radius := 9.5 * HexGrid.SQRT3
	var folds := noise(4.0)
	var spots: Array = range(field.count).filter(func(cell: int) -> bool: return coast[cell] >= 6.0)
	for tries in 60:
		if craters.size() >= wanted or spots.is_empty():
			break
		# The furthest inland of a few.
		var best: int = spots[dice.randi() % spots.size()]
		for i in 6:
			var other: int = spots[dice.randi() % spots.size()]
			if coast[other] > coast[best]:
				best = other
		if Array(craters).any(func(crater: int) -> bool: return field.distance(crater, best) < 24):
			continue
		craters.append(best)
	for crater in craters:
		for cell in field.count:
			var steps := field.distance(cell, crater)
			var away := field.at[cell].distance_to(field.at[crater])
			# Folds in its sides, none at the rim.
			away *= 1.0 + folds.get_noise_2dv(field.at[cell]) * clampf((steps - 2) * 0.2, 0.0, 0.7)
			if away > radius or levels[cell] == 0:
				continue
			var up := pow(clampf((radius - away) / (radius * 0.80), 0.0, 1.0), 1.55)
			levels[cell] = maxi(levels[cell], roundi(4.0 + 24.0 * up))
		for cell in field.disc(crater, 2):
			if field.distance(cell, crater) == 2:
				levels[cell] = 28 + cell % 3
			else:
				levels[cell] = 25
				regions[cell] = MapMaker.LAVA
	return craters


## Single hexes sticking out of or into a cliff join what is round them.
func _smooth_cliffs() -> void:
	for turn in 2:
		var before := levels.duplicate()
		for cell in field.count:
			var own := before[cell]
			if own == 0 or own > VALLEY_TOP:
				continue
			var apart := 0
			var sum := 0
			for other in field.around(cell):
				if before[other] > 0 and before[other] <= VALLEY_TOP and absi(before[other] - own) >= MapMaker.CLIFF:
					apart += 1
					sum += before[other]
			if apart >= 4:
				levels[cell] = roundi(float(sum) / apart)


func _dig_lakes() -> void:
	if recipe.lakes <= 0.0:
		return
	var hollow := noise(5.0, 1)
	var coast := coast_distance()
	var inland := PackedInt32Array()
	var deep := PackedFloat32Array()
	deep.resize(field.count)
	for cell in field.count:
		deep[cell] = hollow.get_noise_2dv(field.at[cell])
		if coast[cell] >= 5.0 and levels[cell] <= VALLEY_TOP:
			inland.append(cell)
	var from := top_share(deep, inland, recipe.lakes)
	var mask := PackedByteArray()
	mask.resize(field.count)
	for cell in inland:
		mask[cell] = int(deep[cell] > from)
	for group in field.groups(mask):
		if group.size() < 4:
			continue
		for cell in group:
			levels[cell] = 0
			_lower_banks(cell)


func _lower_banks(cell: int) -> void:
	for other in field.around(cell):
		if levels[other] > 2 and levels[other] <= VALLEY_TOP and regions[other] != MapMaker.LAVA:
			levels[other] = 2


## Water rises from the sea into clouds, drifts with the wind, and rains down,
## most of all where high ground is in the way; then it seeps downhill. What
## stays on the ground is how wet a cell is.
func _run_climate() -> void:
	var wind := dice.randi() % 6
	var clouds := PackedFloat32Array()
	clouds.resize(field.count)
	moisture.fill(0.1)
	for turn in CLIMATE_ROUNDS:
		var next_clouds := PackedFloat32Array()
		next_clouds.resize(field.count)
		var next_wet := PackedFloat32Array()
		next_wet.resize(field.count)
		for cell in field.count:
			var cloud := clouds[cell]
			var wet := moisture[cell]
			var level := levels[cell]
			if level == 0:
				wet = 1.0
				cloud += 0.5
			else:
				var rises := wet * 0.4
				wet -= rises
				cloud += rises
			var rain := cloud * 0.25
			cloud -= rain
			wet += rain
			# High ground can't hold as much cloud over it.
			var most := 1.0 - level / 24.0
			if cloud > most:
				wet += cloud - most
				cloud = most
			var share := cloud / 9.0
			var runs := wet * 0.25 / 6.0
			for k in 6:
				var next := field.near[cell * 6 + k]
				if next == HexField.NONE:
					continue
				next_clouds[next] += share * (4.0 if k == wind else 1.0)
				if level > 0:
					var drop := levels[next] - level
					if drop < 0:
						wet -= runs
						next_wet[next] += runs
					elif drop == 0:
						wet -= runs * 0.5
						next_wet[next] += runs * 0.5
			next_wet[cell] += wet
		clouds = next_clouds
		for cell in field.count:
			next_wet[cell] = minf(next_wet[cell], 1.0)
		moisture = next_wet


## Every river has one of a few mouths, and follows the easiest way there through
## the land: so they are long, and join up on the way. They start where it is
## high and wet, inland.
func _carve_rivers() -> void:
	var land := land_count()
	var left := roundi(recipe.rivers * land)
	if left < 8:
		return
	var rough := noise(2.4, 2)
	var coast := coast_distance()
	var costs := PackedFloat32Array()
	costs.resize(field.count)
	var shores := PackedInt32Array()
	for cell in field.count:
		if levels[cell] == 0:
			costs[cell] = -1.0
			continue
		if coast[cell] == 1.0:
			shores.append(cell)
		costs[cell] = 1.0 + maxf(rough.get_noise_2dv(field.at[cell]) + 0.35, 0.0) * 14.0 \
				+ (14.0 if levels[cell] > VALLEY_TOP else maxf(levels[cell] - 2.0, 0.0) * 0.8) \
				+ maxf(6.0 - coast[cell], 0.0) * 1.5
	var mouths := _pick_mouths(shores, maxi(roundi(left / 45.0), 1))
	var down := field.ways(mouths, costs)
	# Rivers carved so far, and how many run through each cell.
	var flow: Dictionary[int, int] = {}
	var paths: Array[PackedInt32Array] = []
	for tries in 200:
		if left <= 0:
			break
		var source := HexField.NONE
		var best := 0.0
		for i in 24:
			var cell := dice.randi() % field.count
			if coast[cell] < 4.0 or levels[cell] > VALLEY_TOP + 3 or not down.reaches(cell):
				continue
			var worth := (0.2 + moisture[cell]) * (coast[cell] + levels[cell] + down.cost[cell] * 0.15)
			if worth > best and not _is_near(cell, flow, 6):
				best = worth
				source = cell
		if source == HexField.NONE:
			break
		var path := down.path(source)
		var fresh := PackedInt32Array()
		for cell in path:
			if levels[cell] == 0 and not flow.has(cell):
				break
			flow[cell] = flow.get(cell, 0) + 1
			if flow[cell] == 1:
				fresh.append(cell)
		if fresh.size() < 5:
			for cell in fresh:
				flow.erase(cell)
			continue
		left -= fresh.size()
		paths.append(fresh)
	for path in paths:
		for i in path.size():
			levels[path[i]] = 0
			_lower_banks(path[i])
			# Wider where rivers have joined, and before the sea.
			if flow[path[i]] >= 2 or (path.size() > 18 and i > path.size() * 0.75):
				var side := field.near[path[i] * 6 + 1]
				if side != HexField.NONE and levels[side] <= VALLEY_TOP and not flow.has(side):
					levels[side] = 0
					_lower_banks(side)
	for path in paths:
		var next := dice.randi_range(3, recipe.ford_least)
		for i in path.size():
			if i == next:
				next += dice.randi_range(recipe.ford_least, maxi(recipe.ford_most, recipe.ford_least))
				levels[path[i]] = 1
				var side := field.near[path[i] * 6 + 1]
				if side != HexField.NONE and levels[side] == 0:
					levels[side] = 1


## `count` of `shores`, each the furthest from the ones before of a few tried.
func _pick_mouths(shores: PackedInt32Array, count: int) -> PackedInt32Array:
	var mouths := PackedInt32Array()
	while mouths.size() < count and not shores.is_empty():
		var best := shores[dice.randi() % shores.size()]
		var most := 0
		for i in (12 if not mouths.is_empty() else 0):
			var cell := shores[dice.randi() % shores.size()]
			var near := field.count
			for mouth in mouths:
				near = mini(near, field.distance(cell, mouth))
			if near > most:
				most = near
				best = cell
		mouths.append(best)
	return mouths


func _is_near(cell: int, cells: Dictionary[int, int], reach: int) -> bool:
	for other in field.disc(cell, reach):
		if cells.has(other):
			return true
	return false


## Streams from `crater` to the sea, always lower than the ground they run
## through, with places where they have cooled and can be crossed.
func _pour_lava(crater: int) -> void:
	var rough := noise(3.0, 2)
	var costs := PackedFloat32Array()
	costs.resize(field.count)
	var sea := PackedInt32Array()
	for cell in field.count:
		if levels[cell] == 0:
			sea.append(cell)
		costs[cell] = 1.0 + (rough.get_noise_2dv(field.at[cell]) + 0.6) * 5.0
		# Out over the rim, not back in.
		if field.distance(cell, crater) <= 2:
			costs[cell] = -1.0
	var down := field.ways(sea, costs)
	var turned := dice.randf() * TAU
	for stream in recipe.streams:
		# From the rim, each on its own side.
		var ahead := Vector2.from_angle(turned + TAU * stream / recipe.streams)
		var start := crater
		for cell in field.disc(crater, 3):
			if field.at[cell].dot(ahead) > field.at[start].dot(ahead):
				start = cell
		var path := field.line(crater, start)
		path.append_array(down.path(start).slice(1))
		var level := 25
		var next_ford := dice.randi_range(9, 12)
		for i in path.size():
			var cell := path[i]
			if levels[cell] == 0 or (i > 3 and regions[cell] == MapMaker.LAVA):
				break
			if field.distance(cell, crater) <= 1:
				continue
			var own := levels[cell]
			if i == next_ford:
				next_ford += dice.randi_range(recipe.ford_least, maxi(recipe.ford_most, recipe.ford_least))
				levels[cell] = clampi(own, 2, VALLEY_TOP) if own <= VALLEY_TOP + 2 else own
				regions[cell] = MapMaker.ROCKS
				level = mini(level, maxi(levels[cell], 1))
				continue
			level = maxi(mini(level, own - 1) if i > 2 else 25, 1)
			levels[cell] = level
			regions[cell] = MapMaker.LAVA
