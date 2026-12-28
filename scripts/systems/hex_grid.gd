class_name HexGrid
extends RefCounted

#Note to self: Coordinates are axial (q, r)

const SQRT3: float = 1.7320508075688772

## How far pick() moves along the ray per step, as a fraction of hex_size.
const PICK_STEP: float = 0.05
## Halvings that pin down where the ray entered the terrain, after a step lands
## inside it.
const PICK_REFINE_STEPS: int = 8

## For corner k of a hex: [neighbour offset, corner] naming the same point as
## corner 0 or 1 of that hex (see corner_2d()).
const CORNER_OWNERS: Array = [
	[Vector2i(0, 0), 0], [Vector2i(0, 0), 1], [Vector2i(1, -1), 0],
	[Vector2i(0, -1), 1], [Vector2i(0, -1), 0], [Vector2i(-1, 0), 1],
]

## Returned by pick() when the ray does not hit the map.
const NO_HEX := Vector2i(-2147483648, -2147483648)

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, -1),
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1),
]

var hex_size: float
var height_step: float
var origin: Vector3 = Vector3.ZERO
var heights: Dictionary[Vector2i, int] = {}
## Highest level any hex can have.
var level_count: int = 0
## Level differences of this many or more are cliffs: the road needs a ladder
## to cross them.
var cliff_levels := 3
## Height of the water surface in map space, or -INF without water. Roads on
## water (bridges) run just above it.
var water_y := -INF

func _init(p_hex_size: float = 0.5, p_height_step: float = 1.0) -> void:
	hex_size = p_hex_size
	height_step = p_height_step

static func from_heightmap(image: Image, columns: int, rows: int, p_level_count: int, p_hex_size: float, p_height_step: float) -> HexGrid:
	return from_data(HexMapData.from_image(image, columns, rows, p_level_count),
			p_level_count, p_hex_size, p_height_step)


## A grid with the levels of a painted map. Levels above p_level_count are
## clamped to it.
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


## The origin that puts the middle of a map that size at zero.
static func origin_of(columns: int, rows: int, p_hex_size: float) -> Vector3:
	return Vector3((rows - 1) * 1.5 * p_hex_size * 0.5, 0.0, (columns - 0.5) * SQRT3 * p_hex_size * 0.5)

static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - floori(row / 2.0), row)

## Column and row of an axial hex: the inverse of offset_to_axial().
static func axial_to_offset(hex: Vector2i) -> Vector2i:
	return Vector2i(hex.x + floori(hex.y / 2.0), hex.y)

## Steps between two hexes, moving only to neighbours.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


## Every hex at most `reach` steps from `hex`, itself included.
static func within(hex: Vector2i, reach: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			found.append(hex + Vector2i(q, r))
	return found


## `offset` turned `steps` times 60 degrees clockwise (seen from above), so
## DIRECTIONS[k] becomes DIRECTIONS[k + steps]. Negative steps turn the other
## way.
static func rotate(offset: Vector2i, steps: int) -> Vector2i:
	var turned := offset
	for i in posmod(steps, 6):
		turned = Vector2i(turned.x + turned.y, -turned.x)
	return turned


## The hexes on a straight line from `from` to `to`, both included, each a
## neighbour of the one before.
static func line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var steps := distance(from, to)
	var hexes: Array[Vector2i] = [from]
	for i in range(1, steps + 1):
		var t := float(i) / steps
		# Nudged off exact ties between two hexes, so rounding is consistent.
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

## The hex containing a map-space position (only X and Z matter). May be a hex
## outside the map; check with has_hex().
func world_to_axial(position: Vector3) -> Vector2i:
	var local := position + origin
	var r := local.x / (1.5 * hex_size)
	var q := local.z / (SQRT3 * hex_size) - r * 0.5
	return _round_axial(q, r)


## Corner k of a hex in map space X/Z: k at 60 * k degrees from +X towards +Z,
## so edge k (corner k to k + 1) faces DIRECTIONS[k].
func corner_2d(hex: Vector2i, k: int) -> Vector2:
	# Every corner is worked out from the same one of its three hexes, so all
	# three get exactly the same point.
	var owner: Array = CORNER_OWNERS[k]
	var centre := axial_to_world(hex + owner[0])
	var angle: float = owner[1] * PI / 3.0
	return Vector2(centre.x + cos(angle) * hex_size, centre.z + sin(angle) * hex_size)


## A hex's six corners (see corner_2d()), counter-clockwise in X/Z.
func corners_2d(hex: Vector2i) -> PackedVector2Array:
	var corners := PackedVector2Array()
	corners.resize(6)
	for k in 6:
		corners[k] = corner_2d(hex, k)
	return corners


## The hex a ray (in map space) hits first: the cell under the point where it
## enters the terrain, every hex being a column up to its level. Returns
## NO_HEX if the ray misses the map.
## Walks along the ray in small steps, from where it comes down to the highest
## level until it reaches water level; the first step inside the terrain is
## the hit. Hitting a cliff wall therefore picks the cell on top of that cliff.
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
	var level := get_height(world_to_axial(point))
	return level >= 0 and point.y <= surface_y(Vector2(point.x, point.z), level)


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


## Whether neighbours `a` and `b` are both on the map with a cliff between
## them.
func is_cliff(a: Vector2i, b: Vector2i) -> bool:
	return has_hex(a) and has_hex(b) and absi(get_height(a) - get_height(b)) >= cliff_levels


## Height of the ground at map-space X/Z `_point` on a hex of `level`, for
## things standing on the terrain. Hexes are flat, so the point makes no
## difference; everything asks here so the ground's shape is decided in one place.
func surface_y(_point: Vector2, level: int) -> float:
	return level_to_y(level)


## Height a road runs at on a hex of `level` at `point`: the ground, or on
## water (level 0) a bridge deck a little above the water.
func road_y(point: Vector2, level: int) -> float:
	var ground := surface_y(point, level)
	if level <= 0 and water_y > -INF:
		return maxf(ground, water_y + 0.08 * hex_size)
	return ground
