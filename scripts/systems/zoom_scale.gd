@tool
class_name ZoomScale
extends Resource
## How big something is drawn at each zoom: its true size close up, bigger
## when the camera is far away, so it stays readable over a whole island. Only
## for looks: reach, splash and where things stand don't change. Every tower,
## enemy and marker can have its own (see resources/zoom_scales/).

## How far the camera is from what it looks at, in hexes. Kept up to date by
## RtsCamera.
static var view_distance := 6.0

## Size when zoomed in, as a multiple of the model's own.
@export_range(0.05, 20.0, 0.05, "or_greater") var min_scale: float = 1.0
## Size when zoomed out.
@export_range(0.05, 20.0, 0.05, "or_greater") var max_scale: float = 2.0
## Zoom, in hexes from the camera, up to which it's drawn at min_scale...
@export_range(0.5, 100.0, 0.5, "or_greater") var near_zoom: float = 6.0
## ...and from which it's drawn at max_scale.
@export_range(0.5, 100.0, 0.5, "or_greater") var far_zoom: float = 32.0


## The size at the current zoom.
func factor() -> float:
	return factor_at(view_distance)


func factor_at(zoom: float) -> float:
	if far_zoom <= near_zoom:
		return max_scale if zoom > near_zoom else min_scale
	# Even steps per notch of the mouse wheel, which multiplies the distance.
	var t := clampf(inverse_lerp(log(near_zoom), log(far_zoom), log(maxf(zoom, 0.001))), 0.0, 1.0)
	return min_scale * pow(max_scale / min_scale, t)
