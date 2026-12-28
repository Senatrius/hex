class_name UnitBalance
extends Resource
## The numbers of one scene (see GameBalance): they are put on every copy of it
## the game makes, over whatever the scene says itself.

@export var scene: PackedScene
## Any other of its numbers, by the property's name (burn_dps, splash_cells...).
@export var other: Dictionary[StringName, float] = {}


## Every number there is for it, by property.
func stats() -> Dictionary[StringName, float]:
	return other


## Puts the numbers on `node`, a copy of the scene.
func apply(node: Node, _balance: GameBalance) -> void:
	var numbers := stats()
	for property in numbers:
		if property in node:
			node.set(property, numbers[property])
		else:
			push_error("Balance: %s has no \"%s\"." % [scene.resource_path, property])
