class_name CapitalDefence
extends Node
## The settlements supply the capital nearest to them: each one the enemy still
## holds gives its garrison something, by its kind (RewardPool.supply), and
## capturing it cuts that off for good. So every capture makes a capital's
## siege easier, and which ones to take first depends on the player's towers.
## Campaign islands have one capital, endless ones several.

@export var reward_system: RewardSystem


func _ready() -> void:
	reward_system.pools_assigned.connect(refresh)
	var spawner := reward_system.wave_spawner
	spawner.siege_won.connect(_on_siege_won)
	spawner.garrison_setup = _equip
	refresh()
	reward_system.road_builder().refresh()


func capitals() -> Array[MapSite]:
	return _sites().filter(func(site: MapSite) -> bool: return site.is_capital())


## The capital `site` supplies, taken or not: the one nearest to it. Null if
## there is none.
func capital_of(site: MapSite) -> MapSite:
	var nearest: MapSite = null
	for capital in capitals():
		if nearest == null or HexGrid.distance(capital.anchor(), site.anchor()) \
				< HexGrid.distance(nearest.anchor(), site.anchor()):
			nearest = capital
	return nearest


## Whether `site` still supplies its capital: neither has been captured.
func is_supplying(site: MapSite) -> bool:
	return supply_of(site) != null and not _is_captured(site) and not _is_captured(capital_of(site))


## What `site` gives its capital (its part of its kind's supply), or null.
func supply_of(site: MapSite) -> CapitalSupply:
	var pool := reward_system.pool_of(site)
	var capital := capital_of(site)
	if pool == null or pool.supply == null or capital == null:
		return null
	var sharing := _sites().filter(func(other: MapSite) -> bool:
		return reward_system.pool_of(other) == pool and capital_of(other) == capital).size()
	var part := CapitalSupply.new()
	part.troops_share = pool.supply.troops_share / sharing
	part.armour = pool.supply.armour / sharing
	part.shield = pool.supply.shield / sharing
	return part


## Everything `capital` still gets, added up.
func total(capital: MapSite) -> CapitalSupply:
	var sum := CapitalSupply.new()
	for site in _sites():
		if capital_of(site) == capital and is_supplying(site):
			var supply := supply_of(site)
			sum.troops_share += supply.troops_share
			sum.armour += supply.armour
			sum.shield += supply.shield
	return sum


## "+15 troops", "armour 2, shields 8" and so on, for the player. The troops
## are those `capital` gets.
func describe(supply: CapitalSupply, capital: MapSite) -> String:
	var parts: PackedStringArray = []
	if supply.troops_share > 0.0 and capital != null:
		parts.append("+%d troops" % roundi(capital.own_garrison() * supply.troops_share))
	if supply.armour > 0.0:
		parts.append("armour %s" % str(snappedf(supply.armour, 0.1)).trim_suffix(".0"))
	if supply.shield > 0.0:
		parts.append("shields %s" % str(snappedf(supply.shield, 0.1)).trim_suffix(".0"))
	return ", ".join(parts)


## The state of `capital`, line by line, for its panel.
func report(capital: MapSite) -> String:
	if _is_captured(capital):
		return "It is yours."
	var lines: PackedStringArray = ["Garrison %d.%s" % [capital.garrison(),
			" Capture it to win the island." if capitals().size() == 1 else ""]]
	var next_wave := reward_system.wave_spawner.wave + 1
	if capital.garrison_toughness(next_wave) > next_wave:
		lines.append("Its defenders are as tough as the enemies of wave %d."
				% capital.garrison_toughness(next_wave))
	var supplied: PackedStringArray = []
	for town in _sites():
		var supply := supply_of(town)
		if supply != null and capital_of(town) == capital:
			supplied.append("%s: %s%s" % [town.kind_name, describe(supply, capital),
					"" if is_supplying(town) else " (cut off)"])
	if not supplied.is_empty():
		lines.append("The settlements nearest to it supply it. Capture them to cut it off:")
		lines.append_array(supplied)
	return "\n".join(lines)


## Works out each capital's garrison and what its label says.
func refresh() -> void:
	for capital in capitals():
		var sum := total(capital)
		capital.extra_garrison = roundi(capital.own_garrison() * sum.troops_share)
		# The troops are in the garrison's number already.
		sum.troops_share = 0.0
		capital.note = describe(sum, capital)


func _sites() -> Array[MapSite]:
	return reward_system.road_builder().map.sites


func _is_captured(site: MapSite) -> bool:
	var road := reward_system.road_builder().network
	return road != null and road.captured.has(site.index)


func _on_siege_won(site: MapSite) -> void:
	refresh()
	var supply := supply_of(site)
	var capital := capital_of(site)
	if supply != null and not _is_captured(capital):
		reward_system.wave_spawner.add_message("The capital no longer gets its %s."
				% describe(supply, capital).trim_prefix("+"))
	# The capitals' labels.
	reward_system.road_builder().refresh()


## Gives a defender of a capital what the garrison has.
func _equip(site: MapSite, enemy: Enemy) -> void:
	if site == null or not site.is_capital():
		return
	var sum := total(site)
	enemy.armour += sum.armour
	enemy.shield += sum.shield
