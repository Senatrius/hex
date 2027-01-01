@tool
class_name BoardStyle
extends Resource

const TERRAIN_SHADER := preload("res://assets/shaders/board/board_terrain.gdshader")
const WATER_SHADER := preload("res://assets/shaders/board/board_water.gdshader")

@export_group("Materials")
@export var grass_material: GroundMaterial
@export var forest_material: GroundMaterial
@export var dirt_material: GroundMaterial
@export var rock_material: GroundMaterial
@export var field_material: GroundMaterial
@export var sand_material: GroundMaterial
## On the sides of cliffs, and of small steps.
@export var cliff_material: GroundMaterial
@export var earth_material: GroundMaterial
## Round a grove (see HexFeature.roots).
@export var roots_material: GroundMaterial
## Soft noise for ragged edges, colour drift and cloud shadows.
@export var noise_tex: Texture2D

@export_group("Ground")
## Grass drifts between these two over several hexes.
@export var grass_a := Color(0.40, 0.53, 0.25)
@export var grass_b := Color(0.53, 0.60, 0.31)
## What grass turns into on high ground.
@export var grass_high := Color(0.60, 0.59, 0.39)
@export var forest_floor := Color(0.23, 0.35, 0.18)
@export var dirt := Color(0.62, 0.49, 0.33)
@export var rock := Color(0.59, 0.54, 0.46)
@export var field := Color(0.86, 0.69, 0.30)
@export var sand := Color(0.88, 0.79, 0.57)
## Sides of small steps, and of cliffs.
@export var earth_side := Color(0.52, 0.39, 0.27)
@export var cliff_side := Color(0.50, 0.47, 0.44)
## Bands of lighter and darker stone in cliffs: 0 none, 1 strong.
@export_range(0.0, 1.0, 0.01) var strata := 0.0

@export_group("Grid and edges")
## Half the grid lines' width, as a part of hex_size.
@export_range(0.0, 0.1, 0.001) var line_width := 0.018
@export_range(0.0, 1.0, 0.01) var line_strength := 0.38
## Light along the top of every drop, and shade along the foot of every rise.
@export_range(0.0, 1.0, 0.01) var edge_light := 0.3
@export_range(0.0, 1.0, 0.01) var contact_shade := 0.4

@export_group("Water")
@export var deep := Color(0.08, 0.25, 0.44)
@export var mid := Color(0.13, 0.39, 0.60)
@export var shallow := Color(0.35, 0.68, 0.76)
@export var foam := Color(0.95, 0.98, 1.0)

## Ice along the shores and floes beyond: 0 none, 1 far out to sea.
@export_range(0.0, 1.0, 0.01) var ice := 0.0
@export var ice_color := Color(0.82, 0.91, 0.96)
## How far floes stick out of the water up close, as a part of hex_size.
@export_range(0.0, 0.3, 0.01) var ice_height := 0.09

@export_group("Rain")
## Puddles on open, level ground: 0 none, 1 many.
@export_range(0.0, 1.0, 0.01) var wetness := 0.0
## What they mirror.
@export var puddle_sky := Color(0.55, 0.65, 0.76)

## How dark the shadows of clouds are. 0: none.
@export_range(0.0, 1.0, 0.01) var cloud_shadows := 0.22

@export_group("Snow")
## The level from which on mountains are white. 0: never.
@export_range(0, 60) var snow_line := 0

@export_group("Scenery")
## Snow on roofs, rocks and trees: 0 none, 1 thick.
@export_range(0.0, 1.0, 0.01) var snow_cap := 0.0

@export_group("Strategy map")
## Low and high open ground.
@export var map_low := Color(0.68, 0.75, 0.50)
@export var map_high := Color(0.84, 0.74, 0.55)
@export var map_forest := Color(0.42, 0.58, 0.36)
@export var map_rock := Color(0.70, 0.66, 0.60)
@export var map_town := Color(0.80, 0.68, 0.52)
@export var map_field := Color(0.93, 0.84, 0.52)
## Deep snow.
@export var map_snow := Color(0.97, 0.98, 1.0)
@export var map_lava := Color(0.93, 0.42, 0.18)
## Grid, cliffs and coasts.
@export var map_line := Color(0.25, 0.21, 0.17)
@export var map_sea := Color(0.42, 0.62, 0.74)
@export var map_shallow := Color(0.62, 0.79, 0.85)
## Drawn on every forest and rock hex: white shapes, coloured by the map.
@export var forest_icon: Texture2D
@export var rock_icon: Texture2D
@export_group("")


func terrain_material() -> ShaderMaterial:
	var material := _material(TERRAIN_SHADER, [&"noise_tex", &"grass_a", &"grass_b", &"grass_high", &"forest_floor", &"dirt",
			&"rock", &"field", &"sand", &"earth_side", &"cliff_side", &"strata", &"line_width",
			&"line_strength", &"edge_light", &"contact_shade", &"map_low", &"map_high",
			&"map_forest", &"map_rock", &"map_town", &"map_field", &"map_snow", &"map_lava", &"map_line", &"forest_icon",
			&"rock_icon", &"wetness", &"puddle_sky", &"snow_line", &"mid", &"shallow", &"foam", &"map_shallow"])
	_set_grounds(material)
	return material


func _set_grounds(material: ShaderMaterial) -> void:
	var colors: Array[Image] = []
	var normals: Array[Image] = []
	var roughness: Array[Image] = []
	var occlusion: Array[Image] = []
	var uses := PackedVector4Array()
	for ground: GroundMaterial in [grass_material, forest_material, dirt_material, rock_material,
			field_material, sand_material, cliff_material, earth_material, roots_material]:
		if ground == null:
			ground = GroundMaterial.new()
		var look := ground.material if ground.material != null else StandardMaterial3D.new()
		colors.append(_layer(look.albedo_texture, Color.GRAY, 1024, Image.FORMAT_RGB8))
		normals.append(_layer(look.normal_texture, Color(0.5, 0.5, 1.0), 1024, Image.FORMAT_RG8))
		roughness.append(_layer(look.roughness_texture, Color.WHITE * look.roughness, 512, Image.FORMAT_R8))
		occlusion.append(_layer(look.ao_texture, Color.WHITE, 512, Image.FORMAT_R8))
		uses.append(Vector4(1.0 / (ground.hexes * HexGrid.SQRT3), ground.strength, ground.own_color,
				look.normal_scale if look.normal_texture != null else 0.0))
	material.set_shader_parameter(&"ground_uses", uses)
	material.set_shader_parameter(&"grounds", _layers(colors))
	material.set_shader_parameter(&"normals", _layers(normals))
	material.set_shader_parameter(&"roughness", _layers(roughness))
	material.set_shader_parameter(&"occlusion", _layers(occlusion))


func _layer(texture: Texture2D, plain: Color, size: int, format: Image.Format) -> Image:
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGB8)
	image.fill(plain)
	if texture != null:
		image = texture.get_image()
		image.clear_mipmaps()
		if image.is_compressed():
			image.decompress()
		if image.get_size() != Vector2i(size, size):
			image.resize(size, size)
	image.convert(format)
	image.generate_mipmaps()
	return image


func _layers(images: Array[Image]) -> Texture2DArray:
	var layers := Texture2DArray.new()
	layers.create_from_images(images)
	return layers


func water_material() -> ShaderMaterial:
	return _material(WATER_SHADER, [&"noise_tex", &"deep", &"mid", &"shallow", &"foam",
			&"ice", &"ice_color", &"ice_height", &"map_sea", &"map_shallow"])


func _material(shader: Shader, settings: Array[StringName]) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"cloud_strength", cloud_shadows)
	for setting in settings:
		material.set_shader_parameter(setting, get(setting))
	return material
