class_name RoadStyle
extends Resource

## The road, painted flat on the ground with these materials, the first drawn
## lowest. Give each a higher render_priority than the one before.
@export var painted: Array[Material] = []
## The earth under a road's ramps up to higher hexes.
@export var bank_material: Material
## The props below are made for a road as wide as this mesh.
@export var road: Mesh
## Bridge decks (over water, gaps and the player's own road).
@export var bridge: Mesh
## Ladders up and down cliffs.
@export var ladder: Mesh
## How wide bridges are, compared to the road.
@export_range(0.5, 2.0, 0.05) var bridge_width: float = 1.0
## Things along the roadside (fences, rocks): see RoadProp.
@export var props: Array[RoadProp] = []
