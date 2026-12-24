class_name LongFlightMod
extends TowerMod
## A ballista's bolts fly on past the end of its line.

@export_range(0.5, 10.0, 0.5) var cells: float = 4.0


func extra_flight_cells() -> float:
	return cells
