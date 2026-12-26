class_name TowerLevels
extends Resource
## How a kind of tower levels up (one resource per tower scene, in
## resources/tower_levels/). Every level makes the stats in `growth` a little
## stronger; at the `milestones` (levels 5, 10, 15, 20 by default) the player
## picks one of two upgrades that change what the tower is good at.

@export_range(1, 100) var max_level: int = 20
## Stats that grow every level.
@export var growth: Array[LevelGrowth] = []
@export var milestones: Array[TowerMilestone] = []

@export_group("Cost")
## What level prices are worked out from, in gold. 0 uses the tower's build
## cost (set it for towers that aren't built, like a formation's tower).
@export var cost_base: int = 0
## The first level-up costs this share of that.
@export var cost_share: float = 0.3
## Each level-up after that costs this many times the one before.
@export var cost_growth: float = 1.13
## Levels past this one climb by late_cost_growth instead. Up to here a level is
## an everyday purchase; the last ones are meant for wave 30 and later, or for
## going without nearly everything else.
@export_range(1, 100) var late_from: int = 10
@export var late_cost_growth: float = 1.33


## The gold it costs to go from `level` to the next, for a tower that costs
## `build_cost` (milestones cost more, see TowerMilestone.cost_factor).
func cost_to_level_up(level: int, build_cost: int) -> int:
	var base := cost_base if cost_base > 0 else build_cost
	var price := base * cost_share * pow(cost_growth, mini(level, late_from) - 1) \
			* pow(late_cost_growth, maxi(level - late_from, 0))
	var milestone := milestone_at(level + 1)
	if milestone != null:
		price *= milestone.cost_factor
	return maxi(ceili(price), 1)


## The milestone at `level`, or null.
func milestone_at(level: int) -> TowerMilestone:
	for milestone in milestones:
		if milestone.level == level:
			return milestone
	return null
