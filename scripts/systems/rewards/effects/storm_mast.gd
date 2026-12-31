class_name StormMast
extends RewardEffect

## How near a settlement it must come down, in cells from its closest one.
@export_range(0, 10) var near: int = 3


func _ready() -> void:
	add_to_group(Thunderstorm.MASTS)


func caught_at(hex: Vector2i) -> Vector2i:
	var best := HexGrid.NO_HEX
	var least := near + 1
	for town in captured_towns():
		for cell in town.cells:
			var gap := HexGrid.distance(cell, hex)
			if gap < least:
				least = gap
				best = cell
	return best
