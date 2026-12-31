@tool
class_name GroundTexture
extends Resource

## Any seamless picture, coloured or grey.
@export var image: Texture2D
## How many hexes wide one copy of it is.
@export_range(0.2, 8.0, 0.05) var hexes := 1.0
## How strongly it shows: 0 plain colour, 1 as drawn.
@export_range(0.0, 2.0, 0.05) var strength := 1.0
## 0: coloured by the board style, 1: the picture's own colours.
@export_range(0.0, 1.0, 0.05) var own_color := 0.0
