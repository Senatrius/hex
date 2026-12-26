class_name SkyFlash
extends DirectionalLight3D
## Lightning somewhere in the clouds: the whole island lights up for a moment,
## softly. Now and then by itself, and whenever somebody calls flash(). Never
## if the player has flashes switched off (Settings.flashes).

const GROUP := &"sky_flash"

## Seconds between those that come by themselves, at least and at most.
@export var least_pause: float = 9.0
@export var most_pause: float = 24.0
## How bright those are, and the brightest there is.
@export var far_off: float = 0.35
@export var brightest: float = 1.3
## Seconds it takes to die down.
@export var fade_seconds: float = 0.45

var _strength := 0.0
var _wait := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	shadow_enabled = false
	visible = false
	_wait = randf_range(least_pause, most_pause)


## Lights the sky up, `strength` 0 to 1 of the brightest.
func flash(strength: float) -> void:
	if Settings.flashes():
		_strength = maxf(_strength, strength)


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	_wait -= delta
	if _wait <= 0.0:
		_wait = randf_range(least_pause, most_pause)
		flash(far_off)
	# It swells for a moment instead of jumping there, which is easier on the eyes.
	light_energy = move_toward(light_energy, _strength * brightest, delta * brightest * 8.0)
	_strength = maxf(_strength - delta / fade_seconds, 0.0)
	visible = light_energy > 0.0
