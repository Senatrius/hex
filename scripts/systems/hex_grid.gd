class_name HexGrid
extends RefCounted

#Note to self: Coordinates are axial (q, r)

const SQRT3: float = 1.7320508075688772

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, -1),
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1),
]

const CORNER_OFFSETS: Array[Vector2i] = [
	Vector2i(2, 0), Vector2i(1, 1), Vector2i(-1, 1),
	Vector2i(-2, 0), Vector2i(-1, -1), Vector2i(1, -1),
]

var hex_size: float
var height_step: float
var origin: Vector3 = Vector3.ZERO
var heights: Dictionary[Vector2i, int] = {}

func _init(p_hex_size: float = 0.5, p_height_step: float = 1.0) -> void:
	hex_size = p_hex_size
	height_step = p_height_step

static func from_heightmap(image: Image, columns: int, rows: int, level_count: int, p_hex_size: float, p_height_step: float) -> HexGrid:
	var grid := HexGrid.new(p_hex_size, p_height_step)
	var image_width := image.get_width()
	var image_height := image.get_height()

	for row in rows:
		for col in columns:
			var u := float(col) / float(maxi(columns - 1, 1))
			var v := float(row) / float(maxi(rows - 1, 1))
			var px := roundi(u * float(image_width - 1))
			var py := roundi(v * float(image_height - 1))
			var level := clampi(roundi(image.get_pixel(px, py).r * level_count), 0, level_count)
			grid.heights[offset_to_axial(col, row)] = level

	grid.origin = Vector3((rows - 1) * 1.5 * p_hex_size * 0.5, 0.0, (columns - 0.5) * SQRT3 * p_hex_size * 0.5)
	return grid

static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - floori(row / 2.0), row)

func has_hex(hex: Vector2i) -> bool:
	return heights.has(hex)

func get_height(hex: Vector2i) -> int:
	return heights.get(hex, -1)

func neighbour(hex: Vector2i, direction: int) -> Vector2i:
	return hex + DIRECTIONS[direction]

func axial_to_world(hex: Vector2i) -> Vector3:
	var x := 1.5 * hex_size * hex.y
	var z := SQRT3 * hex_size * (hex.x + hex.y * 0.5)
	return Vector3(x, 0.0, z) - origin

func level_to_y(level: int) -> float:
	return level * height_step

func corner_key(hex: Vector2i, corner: int) -> Vector2i:
	return Vector2i(3 * hex.y, 2 * hex.x + hex.y) + CORNER_OFFSETS[corner]

func corner_to_world(key: Vector2i) -> Vector2:
	return Vector2(
		key.x * 0.5 * hex_size - origin.x,
		key.y * SQRT3 * 0.5 * hex_size - origin.z)
