class_name UnitBalance
extends Resource

@export var scene: PackedScene
## Any other of its numbers, by the property's name (burn_dps, splash_cells...).
@export var other: Dictionary[StringName, float] = {}


func stats() -> Dictionary[StringName, float]:
	return other


func apply(node: Node, _balance: GameBalance) -> void:
	var numbers := stats()
	for property in numbers:
		if property in node:
			node.set(property, numbers[property])
		else:
			push_error("Balance: %s has no \"%s\"." % [scene.resource_path, property])
