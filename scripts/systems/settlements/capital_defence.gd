class_name CapitalDefence
extends Node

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


func capital_of(site: MapSite) -> MapSite:
	var nearest: MapSite = null
	for capital in capitals():
		if nearest == null or HexGrid.distance(capital.anchor(), site.anchor()) \
				< HexGrid.distance(nearest.anchor(), site.anchor()):
			nearest = capital
	return nearest


func is_supplying(site: MapSite) -> bool:
	return supply_of(site) != null and not _is_captured(site) and not _is_captured(capital_of(site))


func supply_of(site: MapSite) -> CapitalSupply:
	var pool := reward_system.pool_of(site)
	var capital := capital_of(site)
	if pool == null or pool.supply == null or capital == null:
		return null
	var sharing := _sites().filter(func(other: MapSite) -> bool:
		return reward_system.pool_of(other) == pool and capital_of(other) == capital).size()
	var part := CapitalSupply.new()
	for group in pool.supply.troops:
		part.troops.append(group.times(1.0 / sharing))
	part.armour = pool.supply.armour / sharing
	part.shield = pool.supply.shield / sharing
	return part


func total(capital: MapSite) -> CapitalSupply:
	var sum := CapitalSupply.new()
	for site in _sites():
		if capital_of(site) == capital and is_supplying(site):
			var supply := supply_of(site)
			for group in supply.troops:
				WaveGroup.add(sum.troops, group)
			sum.armour += supply.armour
			sum.shield += supply.shield
	return sum


func describe(supply: CapitalSupply) -> String:
	var parts: PackedStringArray = []
	for group in supply.troops:
		parts.append("%s x%d" % [group.kind.display_name, group.count])
	if supply.armour > 0.0:
		parts.append("armour")
	if supply.shield > 0.0:
		parts.append("shields")
	return ", ".join(parts)


func report(capital: MapSite) -> String:
	if _is_captured(capital):
		return "It is yours."
	var lines: PackedStringArray = ["Garrison: %s.%s" % [capital.describe_army(),
			" Capture it to win the island." if capitals().size() == 1 else ""]]
	var next_wave := reward_system.wave_spawner.wave + 1
	if capital.garrison_toughness(next_wave) > next_wave:
		lines.append("Its defenders are as tough as the enemies of wave %d."
				% capital.garrison_toughness(next_wave))
	var supplied: PackedStringArray = []
	for town in _sites():
		var supply := supply_of(town)
		if supply != null and capital_of(town) == capital:
			supplied.append("%s: %s%s" % [town.kind_name, describe(supply),
					"" if is_supplying(town) else " (cut off)"])
	if not supplied.is_empty():
		lines.append("The settlements nearest to it supply it. Capture them to cut it off:")
		lines.append_array(supplied)
	return "\n".join(lines)


func refresh() -> void:
	for capital in capitals():
		var sum := total(capital)
		capital.reinforcements = sum.troops.duplicate()
		sum.troops.clear()
		capital.note = describe(sum)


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
				% describe(supply))
	reward_system.road_builder().refresh()


func _equip(site: MapSite, enemy: Enemy) -> void:
	if site == null or not site.is_capital():
		return
	var sum := total(site)
	var spawner := reward_system.wave_spawner
	enemy.armour += sum.armour * spawner.health_factor(site.garrison_toughness(spawner.wave))
	enemy.shield += sum.shield
