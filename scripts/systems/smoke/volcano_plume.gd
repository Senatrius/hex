class_name VolcanoPlume
extends Node3D
## The smoke and glow over the crater, and the eruption. Only looks.

## Always there.
@export var column: CPUParticles3D
## Thrown out in an eruption.
@export var bombs: CPUParticles3D
@export var burst: CPUParticles3D
@export var glow: OmniLight3D
@export var glow_energy: float = 3.0
## How hard the camera shakes, as a part of its distance, and for how long.
@export var shake: float = 0.008
@export var shake_seconds: float = 1.6

var _shaking := 0.0
var _flare := 0.0


func erupt() -> void:
	bombs.restart()
	burst.restart()
	_shaking = shake_seconds
	_flare = 1.0


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	_flare = move_toward(_flare, 0.0, delta / 3.0)
	var time := Time.get_ticks_msec() * 0.001
	glow.light_energy = glow_energy * (0.85 + 0.15 * sin(time * 2.3) * sin(time * 3.7) + _flare * 3.0)
	if _shaking <= 0.0:
		return
	_shaking = maxf(_shaking - delta, 0.0)
	var camera := get_viewport().get_camera_3d() as RtsCamera
	if camera == null:
		return
	var strength := camera.distance * shake * _shaking / shake_seconds
	camera.h_offset = sin(time * 61.0) * strength
	camera.v_offset = sin(time * 47.0 + 1.0) * strength
