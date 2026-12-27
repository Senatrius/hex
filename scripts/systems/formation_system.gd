class_name FormationSystem
extends Node3D
## Finds tower formations and runs them. Whenever a tower is built, sold or
## levelled, or the road changes, it looks for every recipe's shape. Those it
## finds are only offers: nothing happens until the player forms one (see
## form()). Then a structure rises round its towers, which keep working, and the
## recipe's ComboEffect starts. Selling one of the towers, or breaking the road
## it needs, undoes all of that, and so does take_apart().
##
## A tower belongs to one formation at a time. An offer may include towers of a
## formation further down the list of recipes, which it then replaces.

signal formed(formation: Formation)
signal broken(formation: Formation)
## The offers or the formations may be different now.
signal changed

## Rotations (0 to 5 steps clockwise) and mirroring a recipe is tried in.
const ORIENTATIONS := 12

@export var tower_builder: TowerBuilder
@export var recipes: Array[FormationRecipe] = [
	preload("res://resources/formations/citadel.tres"),
	preload("res://resources/formations/dragon.tres"),
	preload("res://resources/formations/storm_crown.tres"),
	preload("res://resources/formations/great_bombard.tres"),
	preload("res://resources/formations/whirlpool.tres"),
	preload("res://resources/formations/sea_of_fire.tres"),
	preload("res://resources/formations/ninepins.tres"),
	preload("res://resources/formations/arrow_rain.tres"),
]
var formations: Array[Formation] = []
## Every complete shape that could be formed now, better recipes first. They may
## share towers.
var offers: Array[Formation] = []
var _hints: FormationHints
## Whether any formation has scenery cleared now.
var _has_cleared := false


func _ready() -> void:
	tower_builder.tower_built.connect(func(_tower: Tower) -> void: update())
	tower_builder.tower_sold.connect(func(_tower: Tower) -> void: update())
	# A level-up may meet a recipe's min_member_level.
	tower_builder.tower_levelled.connect(func(_tower: Tower) -> void: update())
	tower_builder.road_builder.road_changed.connect(update)
	_hints = FormationHints.new()
	_hints.system = self
	_hints.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_hints)


## Breaks formations that no longer hold, and looks for new offers.
func update() -> void:
	for formation in formations.duplicate():
		if not _holds(formation):
			_break(formation)
	offers.clear()
	for recipe in recipes:
		for core in _takeable_towers(recipe):
			offers.append_array(_matches(recipe, core))
	changed.emit()


## What the player can form with `tower` in it, at most one per recipe. The
## ones that replace nothing first.
func offers_with(tower: Tower) -> Array[Formation]:
	var best: Dictionary[FormationRecipe, Formation] = {}
	for offer in offers:
		if tower in offer.members() and (not best.has(offer.recipe)
				or replaced_by(offer).size() < replaced_by(best[offer.recipe]).size()):
			best[offer.recipe] = offer
	return best.values()


## The formations that forming `offer` would break.
func replaced_by(offer: Formation) -> Array[Formation]:
	var replaced: Array[Formation] = []
	for tower in offer.members():
		if tower.formation != null and not replaced.has(tower.formation):
			replaced.append(tower.formation)
	return replaced


## Builds one of `offers`. Returns whether it could.
func form(offer: Formation) -> bool:
	if not offers.has(offer):
		return false
	for formation in replaced_by(offer):
		_break(formation)
	_form(offer)
	update()
	return true


## Leaves the towers of `formation` as they were before it.
func take_apart(formation: Formation) -> void:
	if formations.has(formation):
		_break(formation)
		update()


## Towers `recipe` may use, in the order they were built.
func _takeable_towers(recipe: FormationRecipe) -> Array[Tower]:
	var found: Array[Tower] = []
	for tower: Tower in tower_builder.towers.values():
		if can_take(tower, recipe):
			found.append(tower)
	return found


## Whether `recipe` may use `tower`: it is in no formation, or in one of a
## recipe further down the list.
func can_take(tower: Tower, recipe: FormationRecipe) -> bool:
	return tower.formation == null \
			or recipes.find(tower.formation.recipe) > recipes.find(recipe)


## Every way to complete `recipe` with its core on `core`: a Formation (not yet
## formed) for each set of towers.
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


## Whether `hex` satisfies `slot`, recording what it used in `formation`.
func _fits(slot: FormationSlot, hex: Vector2i, formation: Formation, orientation: int) -> bool:
	match slot.need:
		FormationSlot.Need.TOWER:
			var tower: Tower = tower_builder.towers.get(hex)
			if tower == null or not can_take(tower, formation.recipe) \
					or tower == formation.core or tower in formation.feeders \
					or not is_kind(tower, slot.tower_scene) \
					or not faces(tower, slot.facing, orientation) \
					or not has_perk(tower, slot.perk) \
					or tower.level < formation.recipe.min_member_level:
				return false
			formation.feeders.append(tower)
			return true
		_:
			if not cell_meets(hex, slot.need):
				return false
			if slot.joined:
				var before: Vector2i = formation.cells.keys().back()
				if not _is_joined(before, hex):
					return false
				formation.joints.append([before, hex])
			formation.cells[hex] = slot.need
			return true


func cell_meets(hex: Vector2i, need: int) -> bool:
	match need:
		FormationSlot.Need.ROAD:
			var road := tower_builder.road_builder.network
			return road.has_cell(hex) and hex != road.camp
		FormationSlot.Need.WATER:
			var grid := tower_builder.map.grid
			return grid.has_hex(hex) and grid.get_height(hex) == 0
	return false


## Whether every tower and cell of the formation is still in place.
func _holds(formation: Formation) -> bool:
	for tower in formation.members():
		if not is_instance_valid(tower) or tower.is_queued_for_deletion() \
				or tower_builder.towers.get(tower.cell) != tower:
			return false
	for hex in formation.cells:
		if not cell_meets(hex, formation.cells[hex]):
			return false
	for joint in formation.joints:
		if not _is_joined(joint[0], joint[1]):
			return false
	return true


## Whether the road runs straight from `a` to `b`, neighbours, either way.
func _is_joined(a: Vector2i, b: Vector2i) -> bool:
	var road := tower_builder.road_builder.network
	var from := road.get_cell(a)
	var to := road.get_cell(b)
	return from != null and to != null and (from.previous == to or to.previous == from)


## Whether `tower` faces `facing` (see FormationSlot.facing) once turned by
## `orientation`.
static func faces(tower: Tower, facing: int, orientation: int) -> bool:
	return facing < 0 \
			or HexGrid.DIRECTIONS[tower.facing] == orient(HexGrid.DIRECTIONS[facing], orientation)


static func has_perk(tower: Tower, perk: String) -> bool:
	return perk.is_empty() or tower.perks.any(
			func(taken: TowerPerk) -> bool: return taken.display_name == perk)


## Starts a formation: its structure goes up (`at_once`, or rising) and the
## combo begins.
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


## Keeps trees out of what formations build.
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


## `offset` turned `orientation % 6` steps clockwise, mirrored first when
## orientation is 6 or more.
static func orient(offset: Vector2i, orientation: int) -> Vector2i:
	var mirrored := Vector2i(offset.y, offset.x) if orientation >= 6 else offset
	return HexGrid.rotate(mirrored, orientation % 6)


## Which towers work together can depend on what was built first, so the
## formations are kept, not only the towers.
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
		# It may not be unlocked, in a game from before it had to be.
		if core == null or not recipes.has(recipe) or not can_take(core, recipe):
			continue
		var found := _matches(recipe, core)
		if found.is_empty():
			continue
		var formation := found[0]
		for other in found:
			# Older saves don't say.
			if saved.has("members") and other.has_cells(saved["members"]):
				formation = other
		_form(formation, true)
		if saved.has("tally"):
			formation.tally.load_state(saved["tally"])
		if formation.effect is ChargedCombo:
			(formation.effect as ChargedCombo).charge = saved["charge"]
	update()
