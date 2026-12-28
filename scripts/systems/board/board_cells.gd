class_name BoardCells
extends RefCounted
## The map as a small texture for the board's shaders, one texel per hex:
## red its level, green its ground (HexFeature.Ground), blue how many hexes it
## is from land. Painting only needs the texture updated, not a new mesh.

const FAR := 8
## Up to this many changed hexes the sea is only measured again round them.
const FEW := 600

var texture: ImageTexture
## Added to a hex to get its texel.
var offset := Vector2i.ZERO

var _size := Vector2i.ZERO
var _data := PackedByteArray()


## Fills the texture from the grid. `ground_of` gives each hex's ground
## (func(hex: Vector2i) -> int).
func update(grid: HexGrid, ground_of: Callable) -> void:
	var low := Vector2i(1 << 30, 1 << 30)
	var high := -low
	for hex: Vector2i in grid.heights:
		low = low.min(hex)
		high = high.max(hex)
	_size = high - low + Vector2i.ONE
	offset = -low
	_data = PackedByteArray()
	_data.resize(_size.x * _size.y * 3)
	for hex: Vector2i in grid.heights:
		_set_hex(grid, hex, ground_of)
	_measure_sea(grid)
	_upload()


## The same when only `hexes` have changed.
func change(grid: HexGrid, ground_of: Callable, hexes: Array[Vector2i]) -> void:
	var moved: Array[Vector2i] = []
	for hex in hexes:
		if grid.has_hex(hex):
			var was_land := _data[_at(hex)] > 0
			_set_hex(grid, hex, ground_of)
			if was_land != (_data[_at(hex)] > 0):
				moved.append(hex)
	if moved.size() > FEW:
		_measure_sea(grid)
	elif not moved.is_empty():
		_measure_sea_round(grid, moved)
	_upload()


## Where in the data `hex` is.
func _at(hex: Vector2i) -> int:
	return ((hex.y + offset.y) * _size.x + hex.x + offset.x) * 3


func _set_hex(grid: HexGrid, hex: Vector2i, ground_of: Callable) -> void:
	var at := _at(hex)
	var level := maxi(grid.get_height(hex), 0)
	_data[at] = level
	_data[at + 1] = ground_of.call(hex) if level > 0 else 0


## The same as _measure_sea() where the coast only changed at `moved`.
func _measure_sea_round(grid: HexGrid, moved: Array[Vector2i]) -> void:
	# Whatever is nearer to them than FAR may have changed.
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
				# Those just outside are right as they are.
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
	# Off the map counts as open sea.
	for i in range(2, _data.size(), 3):
		_data[i] = FAR
	var edge: Array[Vector2i] = []
	for hex: Vector2i in grid.heights:
		if grid.heights[hex] > 0:
			_data[_at(hex) + 2] = 0
			edge.append(hex)
	# Steps from land, spreading outwards.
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
	var image := Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RGB8, _data)
	if texture != null and Vector2i(texture.get_size()) == _size:
		texture.update(image)
	else:
		texture = ImageTexture.create_from_image(image)


## Points a board material at the texture.
func apply(material: ShaderMaterial, grid: HexGrid) -> void:
	material.set_shader_parameter(&"cells", texture)
	material.set_shader_parameter(&"cells_offset", offset)
	material.set_shader_parameter(&"board_origin", Vector2(grid.origin.x, grid.origin.z))
	material.set_shader_parameter(&"hex_size", grid.hex_size)
