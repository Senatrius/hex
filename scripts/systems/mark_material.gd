class_name MarkMaterial
extends StandardMaterial3D
## The look of whatever marks hexes: outlines, reach, the held road piece. Flat
## and see-through, over the strategy map's road, and it shows through deep
## snow, though not through towers or hills.

## What deep snow stamps on the screen wherever it can be seen (the same number
## is in deep_snow.gdshader).
const SNOW_STAMP := 1

## Use this instead of albedo_color, which only changes part of it.
var color: Color:
	set(value):
		color = value
		albedo_color = value
		(next_pass as StandardMaterial3D).albedo_color = value


func _init(p_color := Color.WHITE) -> void:
	_flatten(self)
	# Drawn again, whatever is in front, where that is snow.
	var over_snow := StandardMaterial3D.new()
	_flatten(over_snow)
	over_snow.no_depth_test = true
	over_snow.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	over_snow.stencil_flags = BaseMaterial3D.STENCIL_FLAG_READ
	over_snow.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_EQUAL
	over_snow.stencil_reference = SNOW_STAMP
	next_pass = over_snow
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
