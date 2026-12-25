class_name FormationSlot
extends Resource
## One cell of a formation recipe, other than the core.

enum Need {
	## A tower stands here. It feeds the core.
	TOWER,
	## A road cell (not the camp).
	ROAD,
	## A water cell.
	WATER,
}

## Axial offset from the core. Each neighbour of a cell is one of these steps,
## clockwise seen from above: (0, 1), (1, 0), (1, -1), (0, -1), (-1, 0),
## (-1, 1). For example (2, 0) is two steps along (1, 0). Recipes match in
## every rotation and mirrored, so it does not matter which way the shape is
## drawn.
@export var offset: Vector2i
@export var need: Need = Need.TOWER
## For a TOWER slot, the kind of tower needed. Empty means any tower.
@export var tower_scene: PackedScene
## Which way a TOWER slot's tower must face: a step of HexGrid.DIRECTIONS,
## turned along with the recipe. -1: any way.
@export_range(-1, 5) var facing: int = -1
## An upgrade the tower must have taken, by its name ("Oil"). Empty: none.
@export var perk: String = ""
## For a ROAD slot: the road must run straight on to it from the ROAD slot
## before it, not just pass by.
@export var joined: bool = false
