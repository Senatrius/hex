class_name RegionEffects
extends Node
## Puts the painted regions' rules (HexFeature.rules) into play: towers built
## in a region get its TowerRegionRules' stat changes, enemies on its ground
## its EnemyRegionRules' speed and damage. Works out which rules hold where
## whenever the regions change (MapGenerator.regions_changed).
##
## Scene setup: a node with this script in the main scene. Its exports default
## to the siblings named Map, TowerBuilder and FormationSystem.

@export var map: MapGenerator
@export var tower_builder: TowerBuilder
## Optional: merged formation towers (Volley) get their cell's rules too.
@export var formation_system: FormationSystem

## Hex -> the rules in force there.
var _rules: Dictionary[Vector2i, Array] = {}


func _ready() -> void:
	if map == null:
		map = get_parent().get_node_or_null("Map") as MapGenerator
	if tower_builder == null:
		tower_builder = get_parent().get_node_or_null("TowerBuilder") as TowerBuilder
	if formation_system == null:
		formation_system = get_parent().get_node_or_null("FormationSystem") as FormationSystem
	if map != null:
		map.regions_changed.connect(_update)
	if tower_builder != null:
		tower_builder.region_changes_at = changes_for
		tower_builder.region_note_at = note_at
		tower_builder.tower_built.connect(_apply_to)
	if formation_system != null:
		formation_system.formed.connect(_on_formed)
	_update()


func _exit_tree() -> void:
	Enemy.region_effects.clear()


## The region `hex` is in, or null.
func region_at(hex: Vector2i) -> MapRegion:
	if map == null or not map.region_cells.has(hex):
		return null
	return map.map_regions[map.region_cells[hex]]


## The rules in force on `hex`.
func rules_at(hex: Vector2i) -> Array:
	return _rules.get(hex, [])


## The stat changes the region on `hex` makes to `tower`, in order.
func changes_for(tower: Tower, hex: Vector2i) -> Array[StatChange]:
	var changes: Array[StatChange] = []
	for rule: RegionRule in rules_at(hex):
		var tower_rule := rule as TowerRegionRule
		if tower_rule != null and tower_rule.affects(tower):
			changes.append_array(tower_rule.changes)
	return changes


## What the region on `hex` does, for the player: "Forest: Towers here:
## reach -1." Empty where nothing.
func note_at(hex: Vector2i) -> String:
	var rules := rules_at(hex)
	if rules.is_empty():
		return ""
	var region := region_at(hex)
	var lines: PackedStringArray = []
	for rule: RegionRule in rules:
		if rule.description != "":
			lines.append(rule.description)
	var name := region.definition.display_name if region != null else "Here"
	return "%s: %s" % [name, " ".join(lines)]


func _update() -> void:
	_rules.clear()
	Enemy.region_effects.clear()
	if map == null:
		return
	for region in map.map_regions:
		var held: Array = []
		for rule: RegionRule in region.definition.rules:
			if rule != null and rule.applies_to(region):
				held.append(rule)
		if held.is_empty():
			continue
		# Enemy rules multiply up: [ground speed, ground damage, flier speed,
		# flier damage].
		var effect := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
		var any_enemy := false
		for rule in held:
			var enemy_rule := rule as EnemyRegionRule
			if enemy_rule == null:
				continue
			any_enemy = true
			effect[0] *= enemy_rule.speed_factor
			effect[1] *= enemy_rule.damage_factor
			if enemy_rule.affects_fliers:
				effect[2] *= enemy_rule.speed_factor
				effect[3] *= enemy_rule.damage_factor
		for cell in region.cells:
			_rules[cell] = held
			if any_enemy:
				Enemy.region_effects[cell] = effect
	if tower_builder != null:
		for tower: Tower in tower_builder.towers.values():
			_apply_to(tower)
	if formation_system != null:
		for formation in formation_system.formations:
			if formation.tower != null:
				_apply_to(formation.tower)


func _apply_to(tower: Tower) -> void:
	if is_instance_valid(tower) and tower.cell != HexGrid.NO_HEX:
		tower.set_region(changes_for(tower, tower.cell), note_at(tower.cell))


func _on_formed(formation: Formation) -> void:
	if formation.tower != null:
		_apply_to(formation.tower)
