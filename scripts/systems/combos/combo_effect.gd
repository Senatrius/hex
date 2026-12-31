class_name ComboEffect
extends Node3D

## What its towers are built into.
@export var structure: ComboStructure

var formation: Formation

var _stopped := false


func stop() -> void:
	if _stopped:
		return
	_stopped = true
	if structure != null:
		structure.take_down()
	_stop()


func cleared_ground() -> Dictionary:
	return structure.cleared_ground() if structure != null else {}


func facts() -> Array[PackedStringArray]:
	return []


func _stop() -> void:
	pass


func _exit_tree() -> void:
	stop()
