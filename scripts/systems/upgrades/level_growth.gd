class_name LevelGrowth
extends Resource
## How much one of a tower's stats grows with every level past the first:
## linearly, by `percent_per_level` of its base value (so 5% gives +95% at
## level 20). For stats where lower is stronger (fire_interval, a slow's speed
## factor), set `lower_is_better`: the value is divided instead, so it gets
## that much faster or stronger.

## The tower property, such as damage or fire_interval.
@export var property: StringName
@export_range(0.0, 50.0, 0.5, "suffix:%") var percent_per_level: float = 5.0
@export var lower_is_better: bool = false


## `base` at `level`.
func apply(base: Variant, level: int) -> Variant:
	var factor := 1.0 + percent_per_level / 100.0 * (level - 1)
	var result := float(base) / factor if lower_is_better else float(base) * factor
	return roundi(result) if typeof(base) == TYPE_INT else result
