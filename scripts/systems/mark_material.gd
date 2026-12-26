class_name MarkMaterial
extends StandardMaterial3D
## The look of whatever marks hexes: outlines, reach, the held road piece. Flat
## and see-through, over the strategy map's road, and it shows through deep
## snow and smoke (and what they hide), though not through towers or hills.

## What snow and smoke stamp on the screen wherever they can be seen (the same
## number is in deep_snow.gdshader and ash_smoke.gdshader).
const COVER_STAMP := 1

## Use this instead of albedo_color, which only changes part of it.
var color: Color:
	set(value):
		color = value
		albedo_color = value
		(next_pass as StandardMaterial3D).albedo_color = value


func _init(p_color := Color.WHITE) -> void:
	_flatten(self)
	# The parts with something in front, where that is snow or smoke.
	var through := StandardMaterial3D.new()
	_flatten(through)
	through.depth_test = BaseMaterial3D.DEPTH_TEST_INVERTED
	through.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	through.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
	through.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_EQUAL
	through.stencil_reference = COVER_STAMP
	next_pass = through
	color = p_color


## Has the mesh's vertex colours tint it too.
func use_vertex_colors(is_srgb := false) -> void:
	for material: StandardMaterial3D in [self, next_pass]:
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = is_srgb


static func _flatten(material: StandardMaterial3D) -> void:
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = ZoomScale.MARK_ORDER
