class_name Deflector
extends Node3D
## A plate that turns ballista bolts down the road (see PiercingBolt). Whatever
## carries it adds it as a child and says where the road leads.

const GROUP := &"deflectors"
## A bolt already going that way (cosine) isn't turned.
const SAME_WAY := 0.95

## How near its middle a bolt must pass, in cells.
@export var catches_within: float = 0.4
## Cells a bolt flies on from it.
@export var sends_on: float = 5.0

## The ways the road leads from here: flat unit vectors in global space.
var ways: Array[Vector3] = []


func _enter_tree() -> void:
	add_to_group(GROUP)


## Where a bolt flying along `direction` goes from here: down the road, not back
## the way it came. Zero if it just flies on.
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
