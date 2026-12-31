class_name Impact
extends MeshInstance3D

@export var duration: float = 0.3

var radius := 0.5
var color := Color.TRANSPARENT


func _ready() -> void:
	var material := material_override.duplicate() as StandardMaterial3D
	material_override = material
	if color.a > 0.0:
		material.albedo_color = Color(color, material.albedo_color.a)
	scale = Vector3.ONE * radius * 0.3
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector3.ONE * radius, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(queue_free)
