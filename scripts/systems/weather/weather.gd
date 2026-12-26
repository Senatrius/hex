class_name Weather
extends MultiMeshInstance3D
## Something falling (or rising) through the air wherever the camera looks:
## snow, ash. Only looks. Its material is a weather.gdshader.

const GROUP := &"weather"

@export var flakes: int = 1500
## Part of them in the air when nothing special happens.
@export_range(0.0, 1.0, 0.01) var usual: float = 0.4
## The box they fall in, in camera distances.
@export var box_size: float = 1.7
## How many times faster it flies when it is at its thickest: see gust() and
## set_storm().
@export var gust_speed: float = 2.5

var _gust_left := 0.0
var _share := 0.0
var _is_stormy := false
## Seconds it has been falling at its usual speed.
var _clock := 0.0


func _ready() -> void:
	add_to_group(GROUP)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Placed by the shader, so never culled.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	var quads := MultiMesh.new()
	quads.transform_format = MultiMesh.TRANSFORM_3D
	quads.mesh = QuadMesh.new()
	quads.instance_count = flakes
	for i in flakes:
		quads.set_instance_transform(i, Transform3D(Basis.IDENTITY,
				Vector3(dice.randf(), dice.randf(), dice.randf())))
	multimesh = quads
	_share = usual


## A burst of it, for `seconds`.
func gust(seconds: float) -> void:
	_gust_left = maxf(_gust_left, seconds)


## As much of it as there is, until it is switched off again.
func set_storm(on: bool) -> void:
	_is_stormy = on


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	_gust_left = maxf(_gust_left - delta, 0.0)
	_share = move_toward(_share, 1.0 if _gust_left > 0.0 or _is_stormy else usual, delta * 0.5)
	_clock += delta * remap(_share, usual, 1.0, 1.0, gust_speed) if usual < 1.0 else delta
	multimesh.visible_instance_count = roundi(flakes * _share)
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var material := material_override as ShaderMaterial
	if camera == null or material == null:
		return
	visible = camera.map_blend < 0.5
	material.set_shader_parameter(&"clock", _clock)
	material.set_shader_parameter(&"middle", camera.focus)
	material.set_shader_parameter(&"box", camera.distance * box_size)
