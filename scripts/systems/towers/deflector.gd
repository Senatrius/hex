class_name Deflector
extends Node3D

const GROUP := &"deflectors"
const SAME_WAY := 0.95

## How near its middle a bolt must pass, in cells.
@export var catches_within: float = 0.4
## Cells a bolt flies on from it.
@export var sends_on: float = 5.0

var ways: Array[Vector3] = []


func _enter_tree() -> void:
	add_to_group(GROUP)


func turned(direction: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var most := -SAME_WAY
	for way in ways:
		var along := way.dot(direction)
		if along > SAME_WAY:
			return Vector3.ZERO
		if along > most:
			most = along
			best = way
	return best
