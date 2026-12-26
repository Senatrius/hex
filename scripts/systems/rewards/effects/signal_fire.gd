class_name SignalFire
extends RewardEffect
## Towers near the player's settlements get stat changes (more reach, by
## default). The placing preview shows it too.

const SOURCE := &"signal_fire"

## How near a settlement a tower must stand, in cells from its closest one.
@export_range(1, 10) var near: int = 2
@export var changes: Array[StatChange] = []

## Hexes the player's settlements covered when last asked.
var _town_cells := 0


func _ready() -> void:
	system.tower_builder.add_changes_source(SOURCE, changes_at)
	# Settlements get captured and grow.
	system.road_builder().road_changed.connect(_on_road_changed)


func stop() -> void:
	system.tower_builder.remove_changes_source(SOURCE)


func changes_at(_tower: Tower, hex: Vector2i) -> Array[StatChange]:
	return changes if is_near_town(hex, near) else ([] as Array[StatChange])


func _on_road_changed() -> void:
	var count := 0
	for town in captured_towns():
		count += town.cells.size()
	if count != _town_cells:
		_town_cells = count
		system.tower_builder.refresh_changes(SOURCE)
