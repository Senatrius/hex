@tool
class_name BoardStyle
extends Resource
## How the board looks: ground textures, colours, grid lines and water. The
## terrain itself is flat hexes (see BoardTerrain); everything here is drawn by
## its shaders.

const TERRAIN_SHADER := preload("res://assets/shaders/board/board_terrain.gdshader")
const WATER_SHADER := preload("res://assets/shaders/board/board_water.gdshader")

@export_group("Textures")
## Grey brushwork that lightens and darkens the ground's colour: mid grey
## (0.58) leaves it as it is.
@export var grass_tex: Texture2D
@export var dirt_tex: Texture2D
@export var rock_tex: Texture2D
@export var field_tex: Texture2D
## Soft noise for ragged edges, colour drift and cloud shadows.
@export var noise_tex: Texture2D
@export_range(0.0, 1.0, 0.01) var texture_strength := 0.75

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
	return _material(TERRAIN_SHADER, [&"grass_tex", &"dirt_tex", &"rock_tex", &"field_tex",
			&"noise_tex", &"texture_strength", &"grass_a", &"grass_b", &"grass_high", &"forest_floor", &"dirt",
			&"rock", &"field", &"sand", &"earth_side", &"cliff_side", &"line_width",
			&"line_strength", &"edge_light", &"contact_shade", &"map_low", &"map_high",
			&"map_forest", &"map_rock", &"map_town", &"map_field", &"map_snow", &"map_lava", &"map_line", &"forest_icon",
			&"rock_icon", &"wetness", &"puddle_sky", &"snow_line"])


func water_material() -> ShaderMaterial:
	return _material(WATER_SHADER, [&"noise_tex", &"deep", &"mid", &"shallow", &"foam",
			&"ice", &"ice_color", &"ice_height", &"map_sea", &"map_shallow"])


func _material(shader: Shader, settings: Array[StringName]) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for setting in settings:
		material.set_shader_parameter(setting, get(setting))
	return material
