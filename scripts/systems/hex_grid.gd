class_name HexGrid
extends RefCounted

const SQRT3: float = 1.7320508075688772

const PICK_STEP: float = 0.05
const PICK_REFINE_STEPS: int = 8

const CORNER_OWNERS: Array = [
	[Vector2i(0, 0), 0], [Vector2i(0, 0), 1], [Vector2i(1, -1), 0],
	[Vector2i(0, -1), 1], [Vector2i(0, -1), 0], [Vector2i(-1, 0), 1],
]

const LAKE_DIP := 0.35
const NO_HEX := Vector2i(-2147483648, -2147483648)

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, -1),
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1),
]

var hex_size: float
var height_step: float
var origin: Vector3 = Vector3.ZERO
var heights: Dictionary[Vector2i, int] = {}
var level_count: int = 0
var cliff_levels := 3
var water_y := -INF
var lakes: Dictionary[Vector2i, bool] = {}
var ice: Dictionary[Vector2i, bool] = {}

func _init(p_hex_size: float = 0.5, p_height_step: float = 1.0) -> void:
	hex_size = p_hex_size
	height_step = p_height_step

static func from_data(data: HexMapData, p_level_count: int, p_hex_size: float, p_height_step: float) -> HexGrid:
	var grid := HexGrid.new(p_hex_size, p_height_step)
	grid.level_count = p_level_count
	var columns := data.width
	var rows := data.height
	for row in rows:
		for col in columns:
			grid.heights[offset_to_axial(col, row)] = mini(data.get_level(col, row), p_level_count)

	grid.origin = origin_of(columns, rows, p_hex_size)
	return grid


static func origin_of(columns: int, rows: int, p_hex_size: float) -> Vector3:
	return Vector3((rows - 1) * 1.5 * p_hex_size * 0.5, 0.0, (columns - 0.5) * SQRT3 * p_hex_size * 0.5)

static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - floori(row / 2.0), row)

static func axial_to_offset(hex: Vector2i) -> Vector2i:
	return Vector2i(hex.x + floori(hex.y / 2.0), hex.y)

static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


static func within(hex: Vector2i, reach: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			found.append(hex + Vector2i(q, r))
	return found


static func rotate(offset: Vector2i, steps: int) -> Vector2i:
	var turned := offset
	for i in posmod(steps, 6):
		turned = Vector2i(turned.x + turned.y, -turned.x)
	return turned


static func line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var steps := distance(from, to)
	var hexes: Array[Vector2i] = [from]
	for i in range(1, steps + 1):
		var t := float(i) / steps
		hexes.append(_round_axial(lerpf(from.x, to.x, t) + 1e-6, lerpf(from.y, to.y, t) + 1e-6))
	return hexes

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

func world_to_axial(position: Vector3) -> Vector2i:
	var local := position + origin
	var r := local.x / (1.5 * hex_size)
	var q := local.z / (SQRT3 * hex_size) - r * 0.5
	return _round_axial(q, r)


func corner_2d(hex: Vector2i, k: int) -> Vector2:
	var owner: Array = CORNER_OWNERS[k]
	var centre := axial_to_world(hex + owner[0])
	var angle: float = owner[1] * PI / 3.0
	return Vector2(centre.x + cos(angle) * hex_size, centre.z + sin(angle) * hex_size)


func corners_2d(hex: Vector2i) -> PackedVector2Array:
	var corners := PackedVector2Array()
	corners.resize(6)
	for k in 6:
		corners[k] = corner_2d(hex, k)
	return corners


func pick(ray_origin: Vector3, ray_direction: Vector3) -> Vector2i:
	if ray_direction.y >= 0.0:
		return NO_HEX
	var start := maxf((level_to_y(level_count) - ray_origin.y) / ray_direction.y, 0.0)
	var end := (level_to_y(0) - ray_origin.y) / ray_direction.y
	if end < 0.0:
		return NO_HEX

	var horizontal := Vector2(ray_direction.x, ray_direction.z).length()
	var step := minf(PICK_STEP * hex_size / maxf(horizontal, 0.0001),
			0.5 * height_step / -ray_direction.y)
	var outside := start
	var distance := start
	while distance < end + step:
		distance = minf(distance, end)
		if _is_inside_terrain(ray_origin + ray_direction * distance):
			for i in PICK_REFINE_STEPS:
				var middle := (outside + distance) * 0.5
				if _is_inside_terrain(ray_origin + ray_direction * middle):
					distance = middle
				else:
					outside = middle
			return world_to_axial(ray_origin + ray_direction * distance)
		outside = distance
		distance += step
	return NO_HEX


func _is_inside_terrain(point: Vector3) -> bool:
	var level := get_height(world_to_axial(point))
	return level >= 0 and point.y <= surface_y(Vector2(point.x, point.z), level)


static func _round_axial(q: float, r: float) -> Vector2i:
	var s := -q - r
	var round_q := roundf(q)
	var round_r := roundf(r)
	var round_s := roundf(s)
	var moved_q := absf(round_q - q)
	var moved_r := absf(round_r - r)
	var moved_s := absf(round_s - s)
	if moved_q > moved_r and moved_q > moved_s:
		round_q = -round_r - round_s
	elif moved_r > moved_s:
		round_r = -round_q - round_s
	return Vector2i(int(round_q), int(round_r))


func level_to_y(level: int) -> float:
	return level * height_step


func is_cliff(a: Vector2i, b: Vector2i) -> bool:
	return has_hex(a) and has_hex(b) and absi(get_height(a) - get_height(b)) >= cliff_levels


func is_water(hex: Vector2i) -> bool:
	return get_height(hex) <= 0 or lakes.has(hex)


func top_y(hex: Vector2i) -> float:
	var level := get_height(hex)
	if level <= 0:
		return maxf(water_y, 0.0)
	return level_to_y(level) - (LAKE_DIP * height_step if lakes.has(hex) else 0.0)


func surface_y(_point: Vector2, level: int) -> float:
	return level_to_y(level)


func road_y(point: Vector2, level: int) -> float:
	var ground := surface_y(point, level)
	if level <= 0 and water_y > -INF:
		return maxf(ground, water_y + 0.08 * hex_size)
	return ground
