class_name CapitalDefence
extends Node
## The island's settlements supply its capital: each one the enemy still holds
## gives the capital's garrison something, by its kind (RewardPool.supply),
## and capturing it cuts that off for good. So every capture makes the last
## siege easier, and which ones to take first depends on the player's towers.

@export var reward_system: RewardSystem


func _ready() -> void:
	reward_system.pools_assigned.connect(refresh)
	var spawner := reward_system.wave_spawner
	spawner.siege_won.connect(_on_siege_won)
	spawner.garrison_setup = _equip
	refresh()
	reward_system.road_builder().refresh()


## The island's capital, or null.
func capital() -> MapSite:
	for site in reward_system.road_builder().map.sites:
		if site.is_capital():
			return site
	return null


## Whether `site` still supplies the capital.
func is_supplying(site: MapSite) -> bool:
	var road := reward_system.road_builder().network
	return supply_of(site) != null and (road == null or not road.captured.has(site.index))


## What `site` gives the capital (its part of its kind's supply), or null.
func supply_of(site: MapSite) -> CapitalSupply:
	var pool := reward_system.pool_of(site)
	if pool == null or pool.supply == null:
		return null
	var sharing := reward_system.pools.values().count(pool)
	var part := CapitalSupply.new()
	part.troops_share = pool.supply.troops_share / sharing
	part.armour = pool.supply.armour / sharing
	part.shield = pool.supply.shield / sharing
	return part


## Everything the capital still gets, added up.
func total() -> CapitalSupply:
	var sum := CapitalSupply.new()
	for site in reward_system.road_builder().map.sites:
		if is_supplying(site):
			var supply := supply_of(site)
			sum.troops_share += supply.troops_share
			sum.armour += supply.armour
			sum.shield += supply.shield
	return sum


## "+15 troops", "armour 2, shields 8" and so on, for the player.
func describe(supply: CapitalSupply) -> String:
	var parts: PackedStringArray = []
	var site := capital()
	if supply.troops_share > 0.0 and site != null:
		parts.append("+%d troops" % roundi(site.own_garrison() * supply.troops_share))
	if supply.armour > 0.0:
		parts.append("armour %s" % str(snappedf(supply.armour, 0.1)).trim_suffix(".0"))
	if supply.shield > 0.0:
		parts.append("shields %s" % str(snappedf(supply.shield, 0.1)).trim_suffix(".0"))
	return ", ".join(parts)


## The capital's state, line by line, for its panel.
func report() -> String:
	var site := capital()
	if site == null:
		return ""
	var lines: PackedStringArray = ["Garrison %d. Capture it to win the island." % site.garrison()]
	var supplied: PackedStringArray = []
	for town in reward_system.road_builder().map.sites:
		var supply := supply_of(town)
		if supply != null:
			supplied.append("%s: %s%s" % [town.kind_name, describe(supply),
					"" if is_supplying(town) else " (cut off)"])
	if not supplied.is_empty():
		lines.append("Its settlements supply it. Capture them to cut it off:")
		lines.append_array(supplied)
	return "\n".join(lines)


## Works out the capital's garrison and what its label says.
func refresh() -> void:
	var site := capital()
	if site == null:
		return
	var sum := total()
	site.extra_garrison = roundi(site.own_garrison() * sum.troops_share)
	# The troops are in the garrison's number already.
	sum.troops_share = 0.0
	site.note = describe(sum)


func _on_siege_won(site: MapSite) -> void:
	var supply := supply_of(site)
	if supply == null:
		return
	refresh()
	reward_system.wave_spawner.add_message("The capital no longer gets its %s." % describe(supply).trim_prefix("+"))
	# Its label.
	reward_system.road_builder().refresh()


## Gives a defender of the capital what the garrison has.
func _equip(site: MapSite, enemy: Enemy) -> void:
	if site == null or not site.is_capital():
		return
	var sum := total()
	enemy.armour += sum.armour
	enemy.shield += sum.shield
