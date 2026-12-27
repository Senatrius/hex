class_name ComboEffect
extends Node3D
## What a formation (such as Ninepins) adds to its towers, which keep working
## on their own. Each combo is a scene whose root extends this script,
## configured with exports there, named by a FormationRecipe's link_scene.
## FormationSystem sets `formation` before adding it. When the shape breaks it
## calls stop() and frees it: undo anything done to the towers in stop().

## What its towers are built into.
@export var structure: ComboStructure

var formation: Formation

var _stopped := false


## Undoes everything the combo did to its towers and the map, at once (not at
## the end of the frame). Safe to call twice.
func stop() -> void:
	if _stopped:
		return
	_stopped = true
	if structure != null:
		structure.take_down()
	_stop()


## Where it keeps trees away: {hex: [[points, radius], ...]} in map space (see
## MapGenerator.set_clearings()).
func cleared_ground() -> Dictionary:
	return structure.cleared_ground() if structure != null else {}


## What it does in numbers, as [name, value] pairs for the player. Needs only
## `formation`, so it can tell before anything is built. Override in each combo.
func facts() -> Array[PackedStringArray]:
	return []


## What stop() undoes. Override in each combo.
func _stop() -> void:
	pass


func _exit_tree() -> void:
	stop()
