class_name RoadWork
extends Node3D
## Something built onto a road cell that does its work on whoever walks over
## it. RoadWorks places it. Model it with a hex whose corners are 1 unit from
## the middle, standing on the road at the origin, with the road running along
## its Z axis. The road is about 0.35 wide.

## Whether it is for fliers over the cell, instead of those on the ground.
@export var for_fliers: bool = false
## How near its middle an enemy must come to set it off, in cells.
@export_range(0.05, 1.0, 0.01) var trigger_cells: float = 0.3

## Set by RoadWorks before it enters the tree.
var system: RoadWorks
var kind: RoadWorkKind
var hex := HexGrid.NO_HEX

## Who has already set it off this wave (enemy instance ids).
var _met: Dictionary[int, bool] = {}


## A wave is over.
func reset() -> void:
	_met.clear()


func cell_length() -> float:
	return HexGrid.SQRT3 * system.map().grid.hex_size


## Stat changes it makes to `tower` standing next to it. For subclasses.
func changes_for(_tower: Tower) -> Array[StatChange]:
	return []


func _physics_process(_delta: float) -> void:
	for enemy in _arriving():
		if _meet(enemy):
			_met[enemy.get_instance_id()] = true


## An enemy reached it. Returns whether that was it for this enemy (or it is
## asked again next frame). For subclasses.
func _meet(_enemy: Enemy) -> bool:
	return true


## Those close enough that haven't set it off yet.
func _arriving() -> Array[Enemy]:
	var found: Array[Enemy] = []
	var near := trigger_cells * cell_length()
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying != for_fliers \
				or enemy.cell != hex or _met.has(enemy.get_instance_id()) \
				or (not for_fliers and enemy.on_deck()):
			continue
		var gap := enemy.global_position - global_position
		if Vector2(gap.x, gap.z).length() <= near:
			found.append(enemy)
	return found
