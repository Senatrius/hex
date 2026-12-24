class_name HexGrid
extends RefCounted

#Note to self: Coordinates are axial (q, r)

const SQRT3: float = 1.7320508075688772

## How far pick() moves along the ray per step, as a fraction of hex_size.
const PICK_STEP: float = 0.05
## Halvings that pin down where the ray entered the terrain, after a step lands
## inside it.
const PICK_REFINE_STEPS: int = 8

## Where the Z part of a corner's wobble reads the noise: far from the X part,
## so the two are unrelated.
const WOBBLE_Z_SHIFT := Vector2(1031.7, -517.3)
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
## Moves every hex corner a little, so hexes are slightly irregular. Corners
## are shared by three hexes and move together, so hexes still fit. 0 or no
## noise: regular hexes.
var wobble_noise: Noise
## Longest move of a corner, in world units. Keep it under a quarter of
## hex_size so hexes stay convex.
var wobble := 0.0
## Highest level any hex can have.
var level_count: int = 0
## Noise that gives the ground small bumps (see surface_offset()). Sampled in
## hex sizes, so its frequency is per hex. None: flat tops.
var relief_noise: Noise
## Largest bump up or down, in world units.
var relief := 0.0
## Level differences of this many or more are cliffs: the road needs a ladder
## to cross them.
var cliff_levels := 3
## Height of the water surface in map space, or -INF without water. Roads on
## water (bridges) run just above it.
var water_y := -INF
## Share of a hex its flat core covers (the terraced style; 1 for flat hexes
## that meet edge to edge). The road ramps over the rest, like the terrain.
var core_size := 1.0
## Whether the road's ramp between two levels lies wholly on the lower hex (the
## board, whose hexes are flat with walls between them), instead of half on each.
var ramps_on_low_side := false
## The smooth terrain style's settings (see HexShape), or null for the other
## styles. With it, surface_y() follows the smooth terrain.
var shape: HexShapeSettings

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

	grid.origin = Vector3((rows - 1) * 1.5 * p_hex_size * 0.5, 0.0, (columns - 0.5) * SQRT3 * p_hex_size * 0.5)
	return grid

static func offset_to_axial(col: int, row: int) -> Vector2i:
	return Vector2i(col - floori(row / 2.0), row)

## Column and row of an axial hex: the inverse of offset_to_axial().
static func axial_to_offset(hex: Vector2i) -> Vector2i:
	return Vector2i(hex.x + floori(hex.y / 2.0), hex.y)

## Steps between two hexes, moving only to neighbours.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d := a - b
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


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


## The hex the terrain shows at a map-space position (only X and Z matter),
## with its corners wobbled. May be a hex outside the map; check with has_hex().
func hex_at(position: Vector3) -> Vector2i:
	var guess := world_to_axial(position)
	if not _wobbles():
		return guess
	var point := Vector2(position.x, position.z)
	if Geometry2D.is_point_in_polygon(point, corners_2d(guess)):
		return guess
	for direction in DIRECTIONS:
		if Geometry2D.is_point_in_polygon(point, corners_2d(guess + direction)):
			return guess + direction
	return guess


## Corner k of a hex in map space X/Z, wobbled: k at 60 * k degrees from +X
## towards +Z, so edge k (corner k to k + 1) faces DIRECTIONS[k].
func corner_2d(hex: Vector2i, k: int) -> Vector2:
	# Every corner is worked out from the same one of its three hexes, so all
	# three get exactly the same point.
	var owner: Array = CORNER_OWNERS[k]
	var centre := axial_to_world(hex + owner[0])
	var angle: float = owner[1] * PI / 3.0
	var corner := Vector2(centre.x + cos(angle) * hex_size, centre.z + sin(angle) * hex_size)
	if not _wobbles():
		return corner
	var shift := Vector2(wobble_noise.get_noise_2d(corner.x, corner.y),
			wobble_noise.get_noise_2d(corner.x + WOBBLE_Z_SHIFT.x, corner.y + WOBBLE_Z_SHIFT.y))
	# Noise rarely gets near -1 or 1: scaled up, then capped.
	return corner + (shift * 1.75).limit_length(1.0) * wobble


## A hex's six corners (see corner_2d()), counter-clockwise in X/Z.
func corners_2d(hex: Vector2i) -> PackedVector2Array:
	var corners := PackedVector2Array()
	corners.resize(6)
	for k in 6:
		corners[k] = corner_2d(hex, k)
	return corners


## The border of a hex as the terrain shows it: its corners, counter-clockwise
## in map space X/Z.
func cell_outline(hex: Vector2i) -> PackedVector2Array:
	return corners_2d(hex)


func _wobbles() -> bool:
	return wobble > 0.0 and wobble_noise != null


## The hex a ray (in map space) hits first: the cell under the point where it
## enters the terrain, every hex being a column up to its level. Returns
## NO_HEX if the ray misses the map.
## Walks along the ray in small steps, from where it comes down to the highest
## level until it reaches water level; the first step inside the terrain is
## the hit. Hitting a cliff wall therefore picks the cell on top of that cliff.
func pick(ray_origin: Vector3, ray_direction: Vector3) -> Vector2i:
	if ray_direction.y >= 0.0:
		return NO_HEX  # Looking level or upwards never comes down onto the map.
	# The bumps can lift the top above the highest level or dip level 0.
	var start := maxf((level_to_y(level_count) + relief - ray_origin.y) / ray_direction.y, 0.0)
	var end := (level_to_y(0) - relief - ray_origin.y) / ray_direction.y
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
			return hex_at(ray_origin + ray_direction * distance)
		outside = distance
		distance += step
	return NO_HEX


func _is_inside_terrain(point: Vector3) -> bool:
	var level := get_height(hex_at(point))
	if level < 0:
		return false
	var ground := surface_y(Vector2(point.x, point.z), level)
	if shape != null:
		# The smooth terrain dips under the water: water and its shore pick
		# at the water's surface, like the other styles' level 0.
		ground = maxf(ground, minf(water_y, level_to_y(0)) if water_y > -INF else level_to_y(0))
	return point.y <= ground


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


## How far the ground at map-space X/Z `point` is pushed up (or down) from its
## level's height by the bumps. The terrain moves every vertex by this, so it
## is the same for every piece of ground (and cliff) at that spot, and nothing
## cracks open.
func surface_offset(point: Vector2) -> float:
	if relief_noise == null or relief == 0.0:
		return 0.0
	return relief_noise.get_noise_2d(point.x / hex_size, point.y / hex_size) * relief


## Height of the ground at `point` on a hex of `level`: its level plus the
## bumps there. For things standing on the terrain, like towers and the road.
func surface_y(point: Vector2, level: int) -> float:
	if shape != null:
		# The smooth terrain is one surface: its height doesn't depend on
		# which hex asks.
		return HexShape.ground_y(self, point) + surface_offset(point)
	return level_to_y(level) + surface_offset(point)


## Height a road runs at on a hex of `level` at `point`: the ground, or on
## water (level 0) a bridge deck a little above the water.
## Height of `level`'s flat ground at a point, whatever the terrain there is
## (for a bridge deck that keeps the level it set off from).
func level_surface_y(point: Vector2, level: int) -> float:
	if shape != null:
		return HexShape.height_of(shape, level) + surface_offset(point)
	return level_to_y(level) + surface_offset(point)


func road_y(point: Vector2, level: int) -> float:
	var ground := surface_y(point, level)
	if level <= 0 and water_y > -INF:
		return maxf(ground, water_y + 0.08 * hex_size)
	return ground
