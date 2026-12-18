class_name RegionRule
extends Resource
## Something a region does to what's in it (see RegionEffects). Regions hold
## their rules (HexFeature.rules); each kind of rule is a script extending
## this one, and the rules themselves are .tres files in resources/region_rules/.
## Keep rules plain data: the map's features load them, so they mustn't refer
## to gameplay scenes or scripts (see the load-cycle gotcha in the handoff).

## What it does, for the player ("Towers here: reach -1").
@export_multiline var description: String = ""
## Only in regions at least this many hexes big (a dense forest, not a copse).
@export_range(1, 100) var min_region_size: int = 1


## Whether the rule is in force in `region`.
func applies_to(region: MapRegion) -> bool:
	return region != null and region.size() >= min_region_size
