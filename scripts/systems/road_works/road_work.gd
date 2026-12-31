class_name RoadWork
extends Node3D

## Whether it is for fliers over the cell, instead of those on the ground.
@export var for_fliers: bool = false
## How near its middle an enemy must come to set it off, in cells.
@export_range(0.05, 1.0, 0.01) var trigger_cells: float = 0.3

var system: RoadWorks
var kind: RoadWorkKind
var hex := HexGrid.NO_HEX

var _met: Dictionary[int, bool] = {}


func reset() -> void:
	_met.clear()


func cell_length() -> float:
	return HexGrid.SQRT3 * system.map().grid.hex_size


func changes_for(_tower: Tower) -> Array[StatChange]:
	return []


func _physics_process(_delta: float) -> void:
	for enemy in _arriving():
		if _meet(enemy):
			_met[enemy.get_instance_id()] = true


func _meet(_enemy: Enemy) -> bool:
	return true


func _arriving() -> Array[Enemy]:
	var found: Array[Enemy] = []
	var near := trigger_cells * cell_length()
	for enemy in Enemy.all():
		if enemy.flying != for_fliers \
				or enemy.cell != hex or _met.has(enemy.get_instance_id()) \
				or (not for_fliers and enemy.on_deck()):
			continue
		var gap := enemy.global_position - global_position
		if Vector2(gap.x, gap.z).length() <= near:
			found.append(enemy)
	return found
