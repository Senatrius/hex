class_name TowerBalance
extends UnitBalance

## Gold to build it. Its levels get dearer with it.
@export var cost: int = 10
@export var damage: float = 25.0
## Seconds between shots.
@export var fire_interval: float = 1.5
## How much stronger every level makes it, in percent of the number at level 1,
## by the property's name. For fire_interval: that much faster.
@export var percent_per_level: Dictionary[StringName, float] = {}


func stats() -> Dictionary[StringName, float]:
	var all: Dictionary[StringName, float] = {
		&"cost": cost,
		&"damage": damage,
		&"fire_interval": fire_interval,
	}
	all.merge(other, true)
	return all


func apply(node: Node, balance: GameBalance) -> void:
	super(node, balance)
	var tower := node as Tower
	tower.levels = tower.levels.duplicate()
	tower.levels.percent_per_level = percent_per_level
	tower.levels.cost_share = balance.level_cost_share
	tower.levels.cost_growth = balance.level_cost_growth
	tower.levels.late_from = balance.late_from
	tower.levels.late_cost_growth = balance.late_cost_growth
	tower.levels.milestone_cost_factor = balance.milestone_cost_factor
