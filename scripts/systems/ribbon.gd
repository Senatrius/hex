class_name Ribbon
extends MeshInstance3D
## A glowing arc from a feeder to the tower it feeds. pulse() sends a flash
## along it, from the feeder to the tower. The look is in ribbon.gdshader.

const SHADER := preload("res://assets/shaders/ribbon.gdshader")
const SEGMENTS := 16

## Seconds a pulse takes to travel the ribbon.
@export var pulse_duration: float = 0.25

var _material: ShaderMaterial
var _tween: Tween


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material_override = _material


## Builds the arc between two global points. It rises `arc_height` above the
## straight line in the middle and is `width` across.
func build(from: Vector3, to: Vector3, arc_height: float, width: float) -> void:
	# Two strips crossed along the arc, so it reads from any camera angle.
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var lift := side.cross(along).normalized()
	var control := (from + to) * 0.5 + Vector3.UP * arc_height * 2.0
	for strip: Vector3 in [side, lift]:
		var first := vertices.size()
		for i in SEGMENTS + 1:
			var t := float(i) / SEGMENTS
			# A quadratic Bézier: rises arc_height at its middle.
			var point := from.lerp(control, t).lerp(control.lerp(to, t), t)
			vertices.append(to_local(point - strip * width * 0.5))
			vertices.append(to_local(point + strip * width * 0.5))
			uvs.append(Vector2(t, 0.0))
			uvs.append(Vector2(t, 1.0))
		for i in SEGMENTS:
			var a := first + i * 2
			indices.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = array_mesh


## Sends one flash from the feeder to the tower.
func pulse() -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_set_pulse, 0.0, 1.0, pulse_duration)
	_tween.tween_callback(_set_pulse.bind(-1.0))


func _set_pulse(position_along: float) -> void:
	_material.set_shader_parameter(&"pulse", position_along)
