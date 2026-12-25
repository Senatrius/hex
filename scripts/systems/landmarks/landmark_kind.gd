class_name LandmarkKind
extends Resource
## One kind of landmark: what is painted on the map, and the scene that stands
## there in the game. (The feature can't hold the scene itself: map data must
## not refer to gameplay scripts, or loading them goes in a circle.)

@export var feature: HexFeature
## Its root is a Landmark.
@export var scene: PackedScene
