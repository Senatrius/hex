class_name Beacon
extends RewardEffect

## Hexes more that each clears.
@export_range(0, 5) var clears_more: int = 1


func _ready() -> void:
	var veil := _veil()
	if veil != null:
		veil.beacon_clears = clears_more
		veil.has_beacon = true


func stop() -> void:
	var veil := _veil()
	if veil != null:
		veil.beacon_clears = 0
		veil.has_beacon = false


func _veil() -> Veil:
	return get_tree().get_first_node_in_group(Veil.GROUP) as Veil
