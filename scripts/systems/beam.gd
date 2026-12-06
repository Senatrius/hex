class_name Beam
extends MeshInstance3D
## A straight, camera-facing strip between two points that fades out: ropes,
## tracers, laser sights. Add one as a child of whatever shoots and call
## flash(). It is top_level, so it stays where it was drawn if its parent
## turns.

var _left := 0.0
var _time := 1.0
var _material: StandardMaterial3D


func _init() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material
	set_process(false)


func _process(delta: float) -> void:
	_left -= delta
	_material.albedo_color.a = clampf(_left / _time, 0.0, 1.0)
	if _left <= 0.0:
		mesh = null
		set_process(false)


## Draws the strip from `from` to `to` (global space), `width` wide, and fades
## it out over `seconds`. A new flash replaces the last one.
func flash(from: Vector3, to: Vector3, color: Color, width: float, seconds: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var to_camera := (camera.global_position - from) if camera != null else Vector3.UP
	var side := (to - from).cross(to_camera)
	if side.length_squared() < 0.000001:
		side = (to - from).cross(Vector3.RIGHT)
	side = side.normalized() * width * 0.5
	var strip := ImmediateMesh.new()
	strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex: Vector3 in [from - side, from + side, to + side, from - side, to + side, to - side]:
		strip.surface_add_vertex(vertex)
	strip.surface_end()
	mesh = strip
	global_transform = Transform3D.IDENTITY
	_material.albedo_color = color
	_time = maxf(seconds, 0.001)
	_left = _time
	set_process(true)


## Whether a flash is still showing.
func is_showing() -> bool:
	return _left > 0.0
