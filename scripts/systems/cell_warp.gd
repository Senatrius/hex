class_name CellWarp
extends RefCounted
## The noise warp that bends hex borders on the terrain. A point on the terrain
## shows the hex found at the point plus its warp offset. TerrainField builds the
## terrain that way, and everything that must line up with the cells the player
## sees (picking, outlines) asks this class too.

## Noise rarely gets near -1 or 1, so the offset is scaled up by this much (and
## capped at `amount`) to reach `amount` over a fair share of the map.
const GAIN: float = 1.75
## Where the Z offset reads the noise: far from the X offset, so the two are
## unrelated.
const Z_SHIFT := Vector2(1031.7, -517.3)

var noise: Noise
## The longest offset, in world units.
var amount: float

var _noise_x: Noise
var _noise_z: Noise


func _init(p_noise: Noise, p_amount: float) -> void:
	noise = p_noise
	amount = p_amount
	if noise != null:
		_noise_x = _shifted_copy(Vector2.ZERO)
		_noise_z = _shifted_copy(Z_SHIFT)


## The offset at a map-space XZ position: where that point looks for its hex.
func offset_at(position: Vector2) -> Vector2:
	if noise == null or amount <= 0.0:
		return Vector2.ZERO
	var offset := Vector2(_to_unit(_noise_x.get_noise_2d(position.x, position.y)),
			_to_unit(_noise_z.get_noise_2d(position.x, position.y)))
	return (offset * amount * GAIN).limit_length(amount)


## The copy of the noise TerrainField samples for one offset direction. Its own
## offset is replaced by `shift`, exactly as TerrainField does it.
func _shifted_copy(shift: Vector2) -> Noise:
	var copy: Noise = noise.duplicate()
	if copy is FastNoiseLite:
		(copy as FastNoiseLite).offset = Vector3(shift.x, shift.y, 0.0)
	return copy


## TerrainField reads the noise as bytes (0..255 for -1..1), so the same
## rounding is applied here to land on exactly the same cells.
static func _to_unit(value: float) -> float:
	var byte := clampf(floorf((value + 1.0) * 0.5 * 255.0), 0.0, 255.0)
	return (byte - 127.5) / 127.5
