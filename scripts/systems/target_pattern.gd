class_name TargetPattern
extends Resource
## The cells a tower shoots into, relative to the tower's own cell. Towers
## shoot enemies standing in these cells and nothing else, so the player can
## see exactly what a tower covers.
##
## Directional shapes (LINE, CONE, CUSTOM) point along the tower's facing,
## which the player turns in 60 degree steps when placing it. RING is the same
## every way round.

enum Shape {
	## Every cell within `reach` steps, except the first `skip` rings. RING with
	## reach 2 and skip 1 is a donut that can't hit next to the tower.
	RING,
	## A straight line of `reach` cells ahead, starting after `skip` cells.
	## Reach 3 and skip 2 is a single far cell.
	LINE,
	## A wedge ahead that widens by two cells per step (1, 3, 5...), `reach`
	## steps deep, without the first `skip` rows.
	CONE,
	## The cells in `custom_cells`, drawn facing direction 0.
	CUSTOM,
}

@export var shape: Shape = Shape.RING
## How far the shape reaches, in cells.
@export_range(1, 8) var reach: int = 1
## Cells (or rings, or rows) nearest the tower left out.
@export_range(0, 7) var skip: int = 0
## For CUSTOM: axial offsets from the tower, facing direction 0 = (0, 1).
## Neighbours are, clockwise from above: (0, 1), (1, 0), (1, -1), (0, -1),
## (-1, 0), (-1, 1).
@export var custom_cells: Array[Vector2i] = []


## Whether turning the tower changes what it covers.
func is_directional() -> bool:
	return shape != Shape.RING


## The covered offsets from the tower's cell, with the tower facing
## HexGrid.DIRECTIONS[facing].
func offsets(facing: int = 0) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	match shape:
		Shape.RING:
			for q in range(-reach, reach + 1):
				for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
					var distance := HexGrid.distance(Vector2i.ZERO, Vector2i(q, r))
					if distance > skip and distance <= reach:
						cells.append(Vector2i(q, r))
			return cells
		Shape.LINE:
			for step in range(skip + 1, reach + 1):
				cells.append(HexGrid.DIRECTIONS[0] * step)
		Shape.CONE:
			for step in range(skip + 1, reach + 1):
				var axis := HexGrid.DIRECTIONS[0] * step
				# Ring `step`, within step - 1 cells of the axis on either side.
				for q in range(-step, step + 1):
					for r in range(maxi(-step, -q - step), mini(step, -q + step) + 1):
						var cell := Vector2i(q, r)
						if HexGrid.distance(Vector2i.ZERO, cell) == step \
								and HexGrid.distance(cell, axis) <= step - 1:
							cells.append(cell)
		Shape.CUSTOM:
			cells = custom_cells.duplicate()
	var turned: Array[Vector2i] = []
	for cell in cells:
		turned.append(HexGrid.rotate(cell, facing))
	return turned
