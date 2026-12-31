class_name StatChange
extends Resource

enum Op {
	MULTIPLY,
	ADD,
	DIVIDE,
	SET,
}

## The tower property, such as damage, fire_interval or targets_per_shot.
@export var property: StringName
@export var op: Op = Op.MULTIPLY
@export var amount: float = 1.0


func apply(value: Variant) -> Variant:
	if op == Op.SET:
		if typeof(value) == TYPE_BOOL:
			return amount != 0.0
		return roundi(amount) if typeof(value) == TYPE_INT else amount
	var result: float
	match op:
		Op.MULTIPLY:
			result = float(value) * amount
		Op.ADD:
			result = float(value) + amount
		_:
			result = float(value) / amount if amount != 0.0 else float(value)
	return roundi(result) if typeof(value) == TYPE_INT else result
