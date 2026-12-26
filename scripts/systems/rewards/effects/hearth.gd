class_name Hearth
extends RewardEffect
## Keeps the towers near the player's settlements warm in a Blizzard.

## How near a settlement a tower must stand, in cells from its closest one.
@export_range(1, 10) var near: int = 3


func _ready() -> void:
	add_to_group(Blizzard.SHELTERS)


func keeps_warm(hex: Vector2i) -> bool:
	return is_near_town(hex, near)
