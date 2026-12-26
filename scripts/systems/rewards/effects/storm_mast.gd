class_name StormMast
extends RewardEffect
## The player's settlements catch lightning that comes down near them in a
## Thunderstorm, and pass it on to the nearest lightning tower.

## How near a settlement it must come down, in cells from its closest one.
@export_range(0, 10) var near: int = 3


func _ready() -> void:
	add_to_group(Thunderstorm.MASTS)


## The settlement's cell that catches a bolt meant for `hex`, or NO_HEX.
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
