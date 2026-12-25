class_name SignalFire
extends RewardEffect
## Towers near the player's settlements get stat changes (more reach, by
## default). The placing preview shows it too.

const SOURCE := &"signal_fire"

## How near a settlement a tower must stand, in cells from its closest one.
@export_range(1, 10) var near: int = 2
@export var changes: Array[StatChange] = []

## The hexes near a settlement.
var _hexes: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	_find_hexes()
	system.tower_builder.add_changes_source(SOURCE, changes_at)
	# Settlements get captured and grow.
	system.road_builder().road_changed.connect(_on_road_changed)


func stop() -> void:
	system.tower_builder.remove_changes_source(SOURCE)


func changes_at(_tower: Tower, hex: Vector2i) -> Array[StatChange]:
	return changes if _hexes.has(hex) else ([] as Array[StatChange])


func _on_road_changed() -> void:
	var before := _hexes.size()
	_find_hexes()
	# It only ever grows.
	if _hexes.size() != before:
		system.tower_builder.refresh_changes(SOURCE)


func _find_hexes() -> void:
	_hexes.clear()
	for town in captured_towns():
		for cell in town.cells:
			for q in range(-near, near + 1):
				for r in range(maxi(-near, -q - near), mini(near, -q + near) + 1):
					_hexes[cell + Vector2i(q, r)] = true
