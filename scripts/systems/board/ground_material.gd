@tool
class_name GroundMaterial
extends Resource

## Its albedo, normal, roughness and ambient occlusion maps are used, all but
## the albedo optional. Seamless; normal maps in the OpenGL style, as Godot has them.
@export var material: StandardMaterial3D
## How many hexes wide one copy of it is.
@export_range(0.2, 8.0, 0.05) var hexes := 1.0
## How strongly its drawing shows: 0 plain colour, 1 as drawn.
@export_range(0.0, 2.0, 0.01) var strength := 1.0
## 0: coloured by the board style, 1: the material's own colours.
@export_range(0.0, 1.0, 0.05) var own_color := 0.0
