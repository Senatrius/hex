class_name TowerLevels
extends Resource

@export_range(1, 100) var max_level: int = 20
@export var milestones: Array[TowerMilestone] = []

var percent_per_level: Dictionary[StringName, float] = {}
var cost_share := 0.0
var cost_growth := 1.0
var late_from := 10
var late_cost_growth := 1.0
var milestone_cost_factor := 1.0


func grown(property: StringName, base: Variant, level: int) -> Variant:
	if not percent_per_level.has(property):
		return base
	var factor := 1.0 + percent_per_level[property] / 100.0 * (level - 1)
	var result := float(base) / factor if property == &"fire_interval" else float(base) * factor
	return roundi(result) if typeof(base) == TYPE_INT else result


func cost_to_level_up(level: int, build_cost: int) -> int:
	var price := build_cost * cost_share * pow(cost_growth, mini(level, late_from) - 1) \
			* pow(late_cost_growth, maxi(level - late_from, 0))
	if milestone_at(level + 1) != null:
		price *= milestone_cost_factor
	return maxi(ceili(price), 1)


func milestone_at(level: int) -> TowerMilestone:
	for milestone in milestones:
		if milestone.level == level:
			return milestone
	return null
