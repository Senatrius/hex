@tool
class_name SceneryModel
extends Resource
## One kind of thing scattered over the map (a pine, a boulder), with cheaper
## meshes for further away. A HexFeature can mix several. Plain data: the map
## loads it.

## The full mesh, for up close.
@export var mesh: Mesh
## From near to far.
@export var lods: Array[SceneryLod] = []
## Replaces the near mesh's materials, surface by surface; an empty slot keeps
## the mesh's own.
@export var surface_materials: Array[Material] = []
## Each item takes one of these at random. It tints materials that use the
## vertex colour (like the scenery shader). Empty: white.
@export var tints: Array[Color] = []
## This model's share when a feature mixes several.
@export_range(0.0, 10.0, 0.05) var weight: float = 1.0


## The mesh for the near level, with surface_materials put on.
func near_mesh() -> Mesh:
	if mesh == null or surface_materials.is_empty():
		return mesh
	var copy := mesh.duplicate() as Mesh
	for i in mini(surface_materials.size(), copy.get_surface_count()):
		if surface_materials[i] != null:
			copy.surface_set_material(i, surface_materials[i])
	return copy
