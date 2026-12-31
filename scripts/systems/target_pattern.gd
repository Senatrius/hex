class_name TargetPattern
extends Resource

enum Shape {
	RING,
	LINE,
	CONE,
}

@export var shape: Shape = Shape.RING
## How far the shape reaches, in cells.
@export_range(1, 8) var reach: int = 1
## Cells (or rings, or rows) nearest the tower left out.
@export_range(0, 7) var skip: int = 0


func is_directional() -> bool:
	return shape != Shape.RING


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
				for q in range(-step, step + 1):
					for r in range(maxi(-step, -q - step), mini(step, -q + step) + 1):
						var cell := Vector2i(q, r)
						if HexGrid.distance(Vector2i.ZERO, cell) == step \
								and HexGrid.distance(cell, axis) <= step - 1:
							cells.append(cell)
	var turned: Array[Vector2i] = []
	for cell in cells:
		turned.append(HexGrid.rotate(cell, facing))
	return turned
