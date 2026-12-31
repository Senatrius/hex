class_name CaveDark
extends Veil

@export_category("Dark")
## Laid over the whole screen, under every outline and label.
@export var dark_material: ShaderMaterial


func _ready() -> void:
	Enemy.fire_shows = is_on
	super()


func _find_covered() -> Array[Vector2i]:
	var all: Array[Vector2i] = []
	all.assign(map.grid.heights.keys())
	return all


func _materials() -> Array[ShaderMaterial]:
	return [dark_material]


func _make_look() -> void:
	_cover.apply(dark_material, map.grid)
	dark_material.set_shader_parameter(&"level_height", map.grid.height_step)
	var sheet := MeshInstance3D.new()
	sheet.name = "Dark"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	sheet.mesh = quad
	sheet.material_override = dark_material
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(sheet)
