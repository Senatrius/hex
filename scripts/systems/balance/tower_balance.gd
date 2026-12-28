class_name TowerBalance
extends UnitBalance
## The numbers of a kind of tower. What its levels cost is the same share of
## its price for every kind (see GameBalance); its upgrades are in its
## TowerLevels.

## Gold to build it. Its levels get dearer with it.
@export var cost: int = 10
@export var damage: float = 25.0
## Seconds between shots.
@export var fire_interval: float = 1.5
## How much stronger every level makes it, in percent of the number at level 1,
## by the property's name. For fire_interval: that much faster.
@export var percent_per_level: Dictionary[StringName, float] = {}

var _levels: TowerLevels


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
	if tower.levels == null:
		return
	# Every tower of the kind shares them.
	if _levels == null:
		_levels = _tuned(tower.levels, balance)
	tower.levels = _levels


## A copy of `levels` with this balance's prices and growth.
func _tuned(levels: TowerLevels, balance: GameBalance) -> TowerLevels:
	var tuned: TowerLevels = levels.duplicate()
	tuned.cost_share = balance.level_cost_share
	tuned.cost_growth = balance.level_cost_growth
	tuned.late_from = balance.late_from
	tuned.late_cost_growth = balance.late_cost_growth
	var milestones: Array[TowerMilestone] = []
	for milestone in levels.milestones:
		var copy: TowerMilestone = milestone.duplicate()
		copy.cost_factor = balance.milestone_cost_factor
		milestones.append(copy)
	tuned.milestones = milestones
	var growth: Array[LevelGrowth] = []
	for property in percent_per_level:
		var grown := LevelGrowth.new()
		grown.property = property
		grown.percent_per_level = percent_per_level[property]
		# Which way is stronger is the tower's to know.
		grown.lower_is_better = levels.growth.any(func(usual: LevelGrowth) -> bool:
			return usual.property == property and usual.lower_is_better)
		growth.append(grown)
	tuned.growth = growth
	return tuned
