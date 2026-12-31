class_name RegionEffects
extends Node

const SOURCE := &"region"

@export var map: MapGenerator
@export var tower_builder: TowerBuilder


func _ready() -> void:
	tower_builder.add_changes_source(SOURCE, changes_for)
	tower_builder.add_note_source(SOURCE, note_for)
	map.regions_changed.connect(tower_builder.refresh_changes.bind(SOURCE))


func changes_for(_tower: Tower, hex: Vector2i) -> Array[StatChange]:
	var changes: Array[StatChange] = []
	for rule in _rules_at(hex):
		changes.append_array(rule.changes)
	return changes


func note_for(_tower: Tower, hex: Vector2i) -> String:
	var rules := _rules_at(hex)
	if rules.is_empty():
		return ""
	return "%s: %s" % [map.region_definition_at(hex).display_name, " ".join(rules.map(
			func(rule: RegionRule) -> String: return rule.description))]


func _rules_at(hex: Vector2i) -> Array[RegionRule]:
	if not map.region_cells.has(hex):
		return []
	var region := map.map_regions[map.region_cells[hex]]
	return region.definition.rules.filter(func(rule: RegionRule) -> bool:
		return region.cells.size() >= rule.min_region_size)
