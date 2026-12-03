class_name HexGrid
extends RefCounted

#Note to self: Coordinates are axial (q, r)

const SQRT3: float = 1.7320508075688772

## How far pick() moves along the ray per step, as a fraction of hex_size.
const PICK_STEP: float = 0.05
## Halvings that pin down where the ray entered the terrain, after a step lands
## inside it.
const PICK_REFINE_STEPS: int = 8

## Returned by pick() when the ray does not hit the map.
const NO_HEX := Vector2i(-2147483648, -2147483648)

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
## Highest level any hex can have.
var level_count: int = 0

func _init(p_hex_size: float = 0.5, p_height_step: float = 1.0) -> void:
	hex_size = p_hex_size
	height_step = p_height_step

static func from_heightmap(image: Image, columns: int, rows: int, p_level_count: int, p_hex_size: float, p_height_step: float) -> HexGrid:
	var grid := HexGrid.new(p_hex_size, p_height_step)
	grid.level_count = p_level_count
	var image_width := image.get_width()
	var image_height := image.get_height()

	for row in rows:
		for col in columns:
			var u := float(col) / float(maxi(columns - 1, 1))
			var v := float(row) / float(maxi(rows - 1, 1))
			var px := roundi(u * float(image_width - 1))
			var py := roundi(v * float(image_height - 1))
			var level := clampi(roundi(image.get_pixel(px, py).r * p_level_count), 0, p_level_count)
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

## The hex containing a map-space position (only X and Z matter). May be a hex
## outside the map; check with has_hex().
func world_to_axial(position: Vector3) -> Vector2i:
	var local := position + origin
	var r := local.x / (1.5 * hex_size)
	var q := local.z / (SQRT3 * hex_size) - r * 0.5
	return _round_axial(q, r)


## The hex a ray (in map space) hits first, treating every hex as a solid
## column up to its level. Returns NO_HEX if the ray misses the map.
## Walks along the ray in small steps, from where it comes down to the highest
## level until it reaches water level; the first step inside a column is the
## hit. Hitting a cliff wall therefore picks the hex on top of that cliff.
func pick(ray_origin: Vector3, ray_direction: Vector3) -> Vector2i:
	if ray_direction.y >= 0.0:
		return NO_HEX  # Looking level or upwards never comes down onto the map.
	var start := maxf((level_to_y(level_count) - ray_origin.y) / ray_direction.y, 0.0)
	var end := (level_to_y(0) - ray_origin.y) / ray_direction.y
	if end < 0.0:
		return NO_HEX  # The camera is below water level.

	# Small enough steps that the ray cannot skip over a sliver of a hex, nor
	# through a whole level, between two samples.
	var horizontal := Vector2(ray_direction.x, ray_direction.z).length()
	var step := minf(PICK_STEP * hex_size / maxf(horizontal, 0.0001),
			0.5 * height_step / -ray_direction.y)
	var outside := start
	var distance := start
	while distance < end + step:
		distance = minf(distance, end)
		if _is_inside_terrain(ray_origin + ray_direction * distance):
			# The ray entered the terrain somewhere since the last step. Narrow
			# that down, so a hit near a hex's edge picks the right hex.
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
	var height := get_height(world_to_axial(point))
	return height >= 0 and point.y <= level_to_y(height)


## Rounds fractional axial coordinates to the hex that contains them. Rounding
## q and r separately can land in a neighbour, so round all three cube
## coordinates (q + r + s = 0) and recompute the one that moved the most.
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

func corner_key(hex: Vector2i, corner: int) -> Vector2i:
	return Vector2i(3 * hex.y, 2 * hex.x + hex.y) + CORNER_OFFSETS[corner]

func corner_to_world(key: Vector2i) -> Vector2:
	return Vector2(
		key.x * 0.5 * hex_size - origin.x,
		key.y * SQRT3 * 0.5 * hex_size - origin.z)
