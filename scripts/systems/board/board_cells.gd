class_name BoardCells
extends RefCounted

const FAR := 8
const FEW := 600
const CHANNELS := 4

var texture: ImageTexture
var offset := Vector2i.ZERO

var _size := Vector2i.ZERO
var _data := PackedByteArray()


func update(grid: HexGrid, ground_of: Callable, rooted: Dictionary[Vector2i, bool]) -> void:
	var low := Vector2i(1 << 30, 1 << 30)
	var high := -low
	for hex: Vector2i in grid.heights:
		low = low.min(hex)
		high = high.max(hex)
	_size = high - low + Vector2i.ONE
	offset = -low
	_data = PackedByteArray()
	_data.resize(_size.x * _size.y * CHANNELS)
	for hex: Vector2i in grid.heights:
		_set_hex(grid, hex, ground_of, rooted)
	_measure_sea(grid)
	_upload()


func change(grid: HexGrid, ground_of: Callable, rooted: Dictionary[Vector2i, bool],
		hexes: Array[Vector2i]) -> void:
	var moved: Array[Vector2i] = []
	for hex in hexes:
		if grid.has_hex(hex):
			var was_land := _data[_at(hex)] > 0
			_set_hex(grid, hex, ground_of, rooted)
			if was_land != (_data[_at(hex)] > 0):
				moved.append(hex)
	if moved.size() > FEW:
		_measure_sea(grid)
	elif not moved.is_empty():
		_measure_sea_round(grid, moved)
	_upload()


func _at(hex: Vector2i) -> int:
	return ((hex.y + offset.y) * _size.x + hex.x + offset.x) * CHANNELS


func _set_hex(grid: HexGrid, hex: Vector2i, ground_of: Callable, rooted: Dictionary[Vector2i, bool]) -> void:
	var at := _at(hex)
	var level := maxi(grid.get_height(hex), 0)
	_data[at] = level
	_data[at + 1] = ground_of.call(hex) if level > 0 else 0
	_data[at + 3] = int(rooted.has(hex))


func _measure_sea_round(grid: HexGrid, moved: Array[Vector2i]) -> void:
	var inside: Dictionary[Vector2i, bool] = {}
	var ring := moved
	for hex in moved:
		inside[hex] = true
	var by_distance: Array[Array] = []
	for i in FAR + 1:
		by_distance.append([])
	for distance in range(1, FAR + 1):
		var next: Array[Vector2i] = []
		for hex in ring:
			for direction in HexGrid.DIRECTIONS:
				var other := hex + direction
				if inside.has(other) or not grid.heights.has(other):
					continue
				inside[other] = true
				next.append(other)
				if distance == FAR:
					by_distance[_data[_at(other) + 2]].append(other)
		ring = next
	for hex in ring:
		inside.erase(hex)
	for hex in inside:
		var is_land := grid.heights[hex] > 0
		_data[_at(hex) + 2] = 0 if is_land else FAR
		if is_land:
			by_distance[0].append(hex)
	for distance in FAR - 1:
		for hex: Vector2i in by_distance[distance]:
			for direction in HexGrid.DIRECTIONS:
				var other := hex + direction
				if inside.has(other) and _data[_at(other) + 2] > distance + 1:
					_data[_at(other) + 2] = distance + 1
					by_distance[distance + 1].append(other)


func _measure_sea(grid: HexGrid) -> void:
	for i in range(2, _data.size(), CHANNELS):
		_data[i] = FAR
	var edge: Array[Vector2i] = []
	for hex: Vector2i in grid.heights:
		if grid.heights[hex] > 0:
			_data[_at(hex) + 2] = 0
			edge.append(hex)
	for distance in range(1, FAR):
		var next: Array[Vector2i] = []
		for hex in edge:
			for direction in HexGrid.DIRECTIONS:
				var other := hex + direction
				if not grid.heights.has(other):
					continue
				var at := _at(other)
				if _data[at] == 0 and _data[at + 2] == FAR:
					_data[at + 2] = distance
					next.append(other)
		edge = next


func _upload() -> void:
	var image := Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGBA8, _data)
	if texture != null and Vector2i(texture.get_size()) == _size:
		texture.update(image)
	else:
		texture = ImageTexture.create_from_image(image)


func apply(material: ShaderMaterial, grid: HexGrid) -> void:
	material.set_shader_parameter(&"cells", texture)
	material.set_shader_parameter(&"cells_offset", offset)
	material.set_shader_parameter(&"board_origin", Vector2(grid.origin.x, grid.origin.z))
	material.set_shader_parameter(&"hex_size", grid.hex_size)
