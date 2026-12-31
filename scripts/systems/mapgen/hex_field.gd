class_name HexField
extends RefCounted

const NONE := -1

var width: int
var height: int
var count: int
var near := PackedInt32Array()
var at := PackedVector2Array()
var hexes: Array[Vector2i] = []


func _init(p_width: int, p_height: int) -> void:
	width = p_width
	height = p_height
	count = width * height
	near.resize(count * 6)
	at.resize(count)
	hexes.resize(count)
	var middle := Vector2(1.5 * (height - 1) * 0.5, HexGrid.SQRT3 * width * 0.5)
	for i in count:
		@warning_ignore("integer_division")
		var hex := HexGrid.offset_to_axial(i % width, i / width)
		hexes[i] = hex
		at[i] = Vector2(1.5 * hex.y, HexGrid.SQRT3 * (hex.x + hex.y * 0.5)) - middle
		for k in 6:
			near[i * 6 + k] = index(hex + HexGrid.DIRECTIONS[k])


func index(hex: Vector2i) -> int:
	var spot := HexGrid.axial_to_offset(hex)
	if spot.x < 0 or spot.y < 0 or spot.x >= width or spot.y >= height:
		return NONE
	return spot.y * width + spot.x


func around(cell: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for k in 6:
		if near[cell * 6 + k] != NONE:
			found.append(near[cell * 6 + k])
	return found


func disc(cell: int, reach: int) -> PackedInt32Array:
	var found := PackedInt32Array([cell])
	for hex in HexGrid.within(hexes[cell], reach):
		var other := index(hex)
		if other != NONE and other != cell:
			found.append(other)
	return found


func distance(a: int, b: int) -> int:
	return HexGrid.distance(hexes[a], hexes[b])


func line(a: int, b: int) -> PackedInt32Array:
	var cells := PackedInt32Array()
	for hex in HexGrid.line(hexes[a], hexes[b]):
		cells.append(index(hex))
	return cells


func is_border(cell: int, border: int) -> bool:
	var column := cell % width
	@warning_ignore("integer_division")
	var row := cell / width
	return column < border or row < border or column >= width - border or row >= height - border


func ways(sources: PackedInt32Array, costs: PackedFloat32Array) -> Ways:
	var found := Ways.new(count)
	var buckets: Array[PackedInt32Array] = [sources.duplicate()]
	for cell in sources:
		found.cost[cell] = 0.0
	var step := 0
	while step < buckets.size():
		for cell in buckets[step]:
			if roundi(found.cost[cell] * 4.0) != step:
				continue
			for k in 6:
				var next := near[cell * 6 + k]
				if next == NONE or costs[next] < 0.0:
					continue
				var cost := found.cost[cell] + maxf(roundf(costs[next] * 4.0) * 0.25, 0.25)
				if found.cost[next] < 0.0 or cost < found.cost[next]:
					found.cost[next] = cost
					found.back[next] = cell
					var bucket := roundi(cost * 4.0)
					while buckets.size() <= bucket:
						buckets.append(PackedInt32Array())
					buckets[bucket].append(next)
		step += 1
	return found


func walk(sources: PackedInt32Array, open: PackedByteArray, levels: PackedInt32Array, cliff: int) -> Ways:
	var found := Ways.new(count)
	var queue := sources.duplicate()
	for cell in sources:
		found.cost[cell] = 0.0
	var i := 0
	while i < queue.size():
		var cell := queue[i]
		i += 1
		for k in 6:
			var next := near[cell * 6 + k]
			if next != NONE and open[next] != 0 and found.cost[next] < 0.0 \
					and absi(levels[next] - levels[cell]) < cliff:
				found.cost[next] = found.cost[cell] + 1.0
				found.back[next] = cell
				queue.append(next)
	return found


func groups(mask: PackedByteArray) -> Array[PackedInt32Array]:
	var seen := PackedByteArray()
	seen.resize(count)
	var found: Array[PackedInt32Array] = []
	for start in count:
		if mask[start] == 0 or seen[start] != 0:
			continue
		seen[start] = 1
		var group := PackedInt32Array([start])
		var i := 0
		while i < group.size():
			for k in 6:
				var next := near[group[i] * 6 + k]
				if next != NONE and mask[next] != 0 and seen[next] == 0:
					seen[next] = 1
					group.append(next)
			i += 1
		found.append(group)
	found.sort_custom(func(a: PackedInt32Array, b: PackedInt32Array) -> bool: return a.size() > b.size())
	return found


class Ways:
	var cost := PackedFloat32Array()
	var back := PackedInt32Array()

	func _init(count: int) -> void:
		cost.resize(count)
		cost.fill(-1.0)
		back.resize(count)
		back.fill(NONE)

	func reaches(cell: int) -> bool:
		return cost[cell] >= 0.0

	func path(cell: int) -> PackedInt32Array:
		var cells := PackedInt32Array()
		while cell != NONE:
			cells.append(cell)
			cell = back[cell]
		return cells
