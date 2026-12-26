class_name Beacon
extends RewardEffect
## Towers clear more of the smoke, and see through ash clouds (see AshSmoke).

## Hexes more that each clears.
@export_range(0, 5) var clears_more: int = 1


func _ready() -> void:
	var smoke := _smoke()
	if smoke != null:
		smoke.beacon_clears = clears_more
		smoke.has_beacon = true


func stop() -> void:
	var smoke := _smoke()
	if smoke != null:
		smoke.beacon_clears = 0
		smoke.has_beacon = false


func _smoke() -> AshSmoke:
	return get_tree().get_first_node_in_group(AshSmoke.GROUP) as AshSmoke
