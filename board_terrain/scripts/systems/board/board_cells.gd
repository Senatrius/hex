class_name BoardCells
extends RefCounted
## The map as a small texture for the board's shaders, one texel per hex:
## red its level, green its ground (HexFeature.Ground), blue how many hexes it
## is from land. Painting only needs the texture updated, not a new mesh.

const FAR := 8

var texture: ImageTexture
## Added to a hex to get its texel.
var offset := Vector2i.ZERO


## Fills the texture from the grid. `ground_of` gives each hex's ground
## (func(hex: Vector2i) -> int).
func update(grid: HexGrid, ground_of: Callable) -> void:
	var low := Vector2i(1 << 30, 1 << 30)
	var high := -low
	for hex: Vector2i in grid.heights:
		low = low.min(hex)
		high = high.max(hex)
	var size := high - low + Vector2i.ONE
	offset = -low
	var data := PackedByteArray()
	data.resize(size.x * size.y * 3)
	# Off the map counts as open sea.
	for i in range(2, data.size(), 3):
		data[i] = FAR
	var edge: Array[Vector2i] = []
	for hex: Vector2i in grid.heights:
		var level: int = grid.heights[hex]
		var at := ((hex.y - low.y) * size.x + hex.x - low.x) * 3
		data[at] = maxi(level, 0)
		if level > 0:
			data[at + 1] = ground_of.call(hex)
			data[at + 2] = 0
			edge.append(hex)
	# Steps from land, spreading outwards.
	for distance in range(1, FAR):
		var next: Array[Vector2i] = []
		for hex in edge:
			for direction in HexGrid.DIRECTIONS:
				var other := hex + direction
				if not grid.heights.has(other):
					continue
				var at := ((other.y - low.y) * size.x + other.x - low.x) * 3
				if data[at] == 0 and data[at + 2] == FAR:
					data[at + 2] = distance
					next.append(other)
		edge = next
	var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, data)
	if texture != null and Vector2i(texture.get_size()) == size:
		texture.update(image)
	else:
		texture = ImageTexture.create_from_image(image)


## Points a board material at the texture.
func apply(material: ShaderMaterial, grid: HexGrid) -> void:
	material.set_shader_parameter(&"cells", texture)
	material.set_shader_parameter(&"cells_offset", offset)
	material.set_shader_parameter(&"board_origin", Vector2(grid.origin.x, grid.origin.z))
	material.set_shader_parameter(&"hex_size", grid.hex_size)
