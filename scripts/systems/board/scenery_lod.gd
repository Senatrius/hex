@tool
class_name SceneryLod
extends Resource

@export var mesh: Mesh
## Used from this far from the camera, in hexes, until the next level.
@export_range(0.0, 200.0, 0.5, "or_greater") var from_distance: float = 15.0
@export var cast_shadows: bool = true
