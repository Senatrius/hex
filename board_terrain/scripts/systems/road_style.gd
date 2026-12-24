class_name RoadStyle
extends Resource
## How a road looks: short meshes repeated along the road's path (see
## RoadMesh.build_tiled()). Each mesh is one length of road along its Z axis,
## X across, Y up, its top at about y = 0; it's bent to follow the road's curves (RoadBuilder.road_bend) and
## stretched a little so whole copies fit each stretch of road. A region can
## have its own style (HexFeature.road_style).

## Ordinary road on the ground.
@export var road: Mesh
## Bridge decks (over water, gaps and the player's own road). None: the road
## mesh.
@export var bridge: Mesh
## Ladders up and down cliffs. None: the road mesh.
@export var ladder: Mesh
## Length of one copy of a mesh along the road, as a part of its width. 0: the
## mesh's own proportions.
@export_range(0.0, 8.0, 0.05) var tile_length: float = 0.0
## Things along the roadside (fences, rocks): see RoadProp.
@export var props: Array[RoadProp] = []


## The mesh for a stretch of road of this kind.
func mesh_for(kind: int) -> Mesh:
	if kind == RoadMesh.KIND_BRIDGE and bridge != null:
		return bridge
	if kind == RoadMesh.KIND_LADDER and ladder != null:
		return ladder
	return road
