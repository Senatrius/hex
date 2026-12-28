class_name PumpHouse
extends RewardEffect
## Sprayers standing next to water get stat changes (a longer reach and more
## flow, by default). The placing preview shows it too.

const SOURCE := &"pump_house"

@export var changes: Array[StatChange] = []


func _ready() -> void:
	system.tower_builder.add_changes_source(SOURCE, changes_at)


func stop() -> void:
	system.tower_builder.remove_changes_source(SOURCE)


func changes_at(tower: Tower, hex: Vector2i) -> Array[StatChange]:
	return changes if tower is SprayerTower and _is_by_water(hex) else ([] as Array[StatChange])


func _is_by_water(hex: Vector2i) -> bool:
	var grid := system.road_builder().map.grid
	return HexGrid.DIRECTIONS.any(func(direction: Vector2i) -> bool:
		return grid.has_hex(hex + direction) and grid.get_height(hex + direction) <= 0)
