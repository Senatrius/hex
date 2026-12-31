class_name FormationSystem
extends Node3D

signal formed(formation: Formation)
signal broken(formation: Formation)
signal changed

const ORIENTATIONS := 12

@export var tower_builder: TowerBuilder
@export var recipes: Array[FormationRecipe] = [
	preload("res://resources/formations/citadel.tres"),
	preload("res://resources/formations/storm_bolt.tres"),
	preload("res://resources/formations/ring_of_fire.tres"),
	preload("res://resources/formations/loaded_shot.tres"),
	preload("res://resources/formations/fireball.tres"),
	preload("res://resources/formations/dragnet.tres"),
	preload("res://resources/formations/live_water.tres"),
	preload("res://resources/formations/arrow_rain.tres"),
]
var formations: Array[Formation] = []
var offers: Array[Formation] = []
var _hints: FormationHints
var _has_cleared := false


func _ready() -> void:
	tower_builder.tower_built.connect(func(_tower: Tower) -> void: update())
	tower_builder.tower_sold.connect(func(_tower: Tower) -> void: update())
	tower_builder.tower_levelled.connect(func(_tower: Tower) -> void: update())
	tower_builder.road_builder.road_changed.connect(update)
	_hints = FormationHints.new()
	_hints.system = self
	_hints.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_hints)


func update() -> void:
	for formation in formations.duplicate():
		if not _holds(formation):
			_break(formation)
	offers.clear()
	for recipe in recipes:
		for core in _takeable_towers(recipe):
			offers.append_array(_matches(recipe, core))
	changed.emit()


func offers_with(tower: Tower) -> Array[Formation]:
	var best: Dictionary[FormationRecipe, Formation] = {}
	for offer in offers:
		if tower in offer.members() and (not best.has(offer.recipe)
				or replaced_by(offer).size() < replaced_by(best[offer.recipe]).size()):
			best[offer.recipe] = offer
	return best.values()


func replaced_by(offer: Formation) -> Array[Formation]:
	var replaced: Array[Formation] = []
	for tower in offer.members():
		if tower.formation != null and not replaced.has(tower.formation):
			replaced.append(tower.formation)
	return replaced


func form(offer: Formation) -> bool:
	if not offers.has(offer):
		return false
	for formation in replaced_by(offer):
		_break(formation)
	_form(offer)
	update()
	return true


func take_apart(formation: Formation) -> void:
	if formations.has(formation):
		_break(formation)
		update()


func _takeable_towers(recipe: FormationRecipe) -> Array[Tower]:
	var found: Array[Tower] = []
	for tower: Tower in tower_builder.towers.values():
		if can_take(tower, recipe):
			found.append(tower)
	return found


func can_take(tower: Tower, recipe: FormationRecipe) -> bool:
	return tower.formation == null \
			or recipes.find(tower.formation.recipe) > recipes.find(recipe)


func _matches(recipe: FormationRecipe, core: Tower) -> Array[Formation]:
	var found: Array[Formation] = []
	if not is_kind(core, recipe.core_scene) or core.level < recipe.min_member_level:
		return found
	for orientation in ORIENTATIONS:
		if not faces(core, recipe.core_facing, orientation):
			continue
		var formation := Formation.new()
		formation.recipe = recipe
		formation.core = core
		if recipe.slots.all(func(slot: FormationSlot) -> bool:
				return _fits(slot, core.cell + orient(slot.offset, orientation), formation, orientation)) \
				and not found.any(formation.is_same):
			found.append(formation)
	return found


func _fits(slot: FormationSlot, hex: Vector2i, formation: Formation, orientation: int) -> bool:
	match slot.need:
		FormationSlot.Need.TOWER:
			var tower: Tower = _touching(slot, formation) if slot.touching \
					else tower_builder.occupied.get(hex)
			if tower == null or not _suits(tower, slot, formation) \
					or not faces(tower, slot.facing, orientation):
				return false
			formation.feeders.append(tower)
			return true
		_:
			if not is_road(hex):
				return false
			if slot.joined:
				var before: Vector2i = formation.cells.keys().back()
				if not _is_joined(before, hex):
					return false
				formation.joints.append([before, hex])
			formation.cells[hex] = true
			return true


func _suits(tower: Tower, slot: FormationSlot, formation: Formation) -> bool:
	return can_take(tower, formation.recipe) and tower != formation.core \
			and not tower in formation.feeders and is_kind(tower, slot.tower_scene) \
			and tower.level >= formation.recipe.min_member_level


func _touching(slot: FormationSlot, formation: Formation) -> Tower:
	var found: Tower = null
	for tower: Tower in tower_builder.towers.values():
		if _suits(tower, slot, formation) and tower.gap_to(formation.core) == 1 \
				and (found == null or (found.formation != null and tower.formation == null)):
			found = tower
	return found


func is_road(hex: Vector2i) -> bool:
	var road := tower_builder.road_builder.network
	return road.has_cell(hex) and hex != road.camp


func _holds(formation: Formation) -> bool:
	for tower in formation.members():
		if not is_instance_valid(tower) or tower.is_queued_for_deletion() \
				or tower_builder.towers.get(tower.cell) != tower:
			return false
	for hex in formation.cells:
		if not is_road(hex):
			return false
	for joint in formation.joints:
		if not _is_joined(joint[0], joint[1]):
			return false
	return true


func _is_joined(a: Vector2i, b: Vector2i) -> bool:
	var road := tower_builder.road_builder.network
	var from := road.get_cell(a)
	var to := road.get_cell(b)
	return from != null and to != null and (from.previous == to or to.previous == from)


static func faces(tower: Tower, facing: int, orientation: int) -> bool:
	return facing < 0 \
			or HexGrid.DIRECTIONS[tower.facing] == orient(HexGrid.DIRECTIONS[facing], orientation)


func _form(formation: Formation, at_once: bool = false) -> void:
	for member in formation.members():
		member.formation = formation
	var effect := formation.recipe.link_scene.instantiate() as ComboEffect
	effect.formation = formation
	formation.effect = effect
	add_child(effect)
	if effect.structure != null:
		effect.structure.build(formation, at_once)
	formations.append(formation)
	_clear_scenery()
	formed.emit(formation)


func _clear_scenery() -> void:
	var cleared := {}
	for formation in formations:
		cleared.merge(formation.effect.cleared_ground())
	if not cleared.is_empty() or _has_cleared:
		tower_builder.map.set_clearings(&"formations", cleared)
	_has_cleared = not cleared.is_empty()


func _break(formation: Formation) -> void:
	formation.effect.stop()
	formation.effect.queue_free()
	for member in formation.members():
		if is_instance_valid(member):
			member.formation = null
	formations.erase(formation)
	_clear_scenery()
	broken.emit(formation)


static func is_kind(tower: Tower, scene: PackedScene) -> bool:
	return scene == null or tower.scene_file_path == scene.resource_path


static func orient(offset: Vector2i, orientation: int) -> Vector2i:
	var mirrored := Vector2i(offset.y, offset.x) if orientation >= 6 else offset
	return HexGrid.rotate(mirrored, orientation % 6)


func save_state() -> Dictionary:
	var saved: Array[Dictionary] = []
	for formation in formations:
		var charged := formation.effect as ChargedCombo
		saved.append({
			"recipe": formation.recipe.resource_path,
			"core": formation.core.cell,
			"members": formation.member_cells(),
			"tally": formation.tally.save_state(),
			"charge": charged.charge if charged != null else 0.0,
		})
	return {"formations": saved}


func load_state(state: Dictionary) -> void:
	for formation in formations.duplicate():
		_break(formation)
	for saved: Dictionary in state["formations"]:
		var recipe: FormationRecipe = load(saved["recipe"])
		var core: Tower = tower_builder.towers.get(saved["core"])
		if core == null or not recipes.has(recipe) or not can_take(core, recipe):
			continue
		var found := _matches(recipe, core)
		if found.is_empty():
			continue
		var formation := found[0]
		for other in found:
			if saved.has("members") and other.has_cells(saved["members"]):
				formation = other
		_form(formation, true)
		if saved.has("tally"):
			formation.tally.load_state(saved["tally"])
		if formation.effect is ChargedCombo:
			(formation.effect as ChargedCombo).charge = saved["charge"]
	update()
