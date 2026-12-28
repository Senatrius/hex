class_name Impact
extends MeshInstance3D
## A short burst that grows to `radius` and fades out, then frees itself.
## Projectiles spawn it where they land. The mesh is a unit-radius shape.

@export var duration: float = 0.3

## Set by the projectile before the impact enters the tree.
var radius := 0.5
## Its colour, if not its material's.
var color := Color.TRANSPARENT


func _ready() -> void:
	# Each burst fades on its own, so it needs its own copy of the material.
	var material := material_override.duplicate() as StandardMaterial3D
	material_override = material
	if color.a > 0.0:
		material.albedo_color = Color(color, material.albedo_color.a)
	scale = Vector3.ONE * radius * 0.3
	# Grows frame by frame, not in the game's steps.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "scale", Vector3.ONE * radius, duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, duration)
	tween.chain().tween_callback(queue_free)
