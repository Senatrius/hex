class_name LookoutPoint
extends Node3D
## Someone who points out enemies to snipers: every sniper on the island can
## shoot into the cells it watches, whatever its own reach.

const GROUP := &"lookout_points"

## Hexes round its own it watches.
@export_range(0, 4) var watches_within: int = 1

## The hex it stands on; nothing is watched without one.
var hex := HexGrid.NO_HEX:
	set(value):
		if hex == value:
			return
		hex = value
		if is_inside_tree():
			Tower.refresh_all(get_tree())


func _enter_tree() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	remove_from_group(GROUP)
	if hex != HexGrid.NO_HEX:
		Tower.refresh_all.call_deferred(get_tree())


func watched_cells() -> Array[Vector2i]:
	return [] as Array[Vector2i] if hex == HexGrid.NO_HEX else HexGrid.within(hex, watches_within)
