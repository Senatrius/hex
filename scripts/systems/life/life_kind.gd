class_name LifeKind
extends Resource

enum Home { ANYWHERE, WOODS, MEADOW, SEA, SHORE, LAKE, ROOFS }

@export var display_name: String = ""
@export var mesh: Mesh
## Moves each one: the instance's custom data is a dice (x), how far it roams in
## world units (y), its turn on the way round (z) and a second dice (w).
@export var material: Material
@export var home: Home = Home.ANYWHERE
## One group for so many hexes it could live on.
@export_range(1, 500) var hexes_each: int = 60
@export_range(1, 400) var most_groups: int = 12
## Animals in a group.
@export_range(1, 20) var least: int = 1
@export_range(1, 20) var most: int = 1
## All in hexes: how far from each other, how far they roam, how high up.
@export_range(0.0, 3.0, 0.05) var spread: float = 0.4
@export_range(0.0, 8.0, 0.1) var roams: float = 0.0
@export_range(0.0, 6.0, 0.05) var height: float = 0.0
@export_range(0.05, 5.0, 0.05) var min_size: float = 0.8
@export_range(0.05, 5.0, 0.05) var max_size: float = 1.2
@export var tints: Array[Color] = [Color.WHITE]
@export var cast_shadows: bool = false
