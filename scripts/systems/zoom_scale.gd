@tool
class_name ZoomScale
extends Resource

const MAP_LAYER := 1 << 19
const MARK_ORDER := 5

static var view_distance := 6.0
static var map_blend := 0.0

enum OnMap {
	VANISH,
	KEEP_SCREEN_SIZE,
}

## Size when zoomed in, as a multiple of the model's own.
@export_range(0.05, 20.0, 0.05, "or_greater") var min_scale: float = 1.0
## Size when zoomed out.
@export_range(0.05, 20.0, 0.05, "or_greater") var max_scale: float = 2.0
## Zoom, in hexes from the camera, up to which it's drawn at min_scale...
@export_range(0.5, 100.0, 0.5, "or_greater") var near_zoom: float = 6.0
## ...and from which it's drawn at max_scale.
@export_range(0.5, 100.0, 0.5, "or_greater") var far_zoom: float = 32.0

## What it does on the strategy map.
@export var on_map: OnMap = OnMap.VANISH


func factor() -> float:
	var size := factor_at(view_distance)
	if map_blend <= 0.0:
		return size
	if on_map == OnMap.KEEP_SCREEN_SIZE:
		return size * maxf(view_distance / far_zoom, 1.0)
	return size * maxf(1.0 - map_blend, 0.02)


static func line_scale() -> float:
	return lerpf(1.0, clampf(view_distance / 24.0, 1.0, 5.0), map_blend)


func factor_at(zoom: float) -> float:
	if far_zoom <= near_zoom:
		return max_scale if zoom > near_zoom else min_scale
	var t := clampf(inverse_lerp(log(near_zoom), log(far_zoom), log(maxf(zoom, 0.001))), 0.0, 1.0)
	return min_scale * pow(max_scale / min_scale, t)
