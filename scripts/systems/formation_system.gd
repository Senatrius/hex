class_name FormationSystem
extends Node3D
## Finds tower formations and runs them. Whenever a tower is built, sold or
## levelled, or the road changes, it checks every recipe. A completed shape
## starts the recipe's ComboEffect; its towers keep working, and ribbons join
## them and pulse when the combo does something. Breaking the shape (selling one
## of its towers, say) undoes all of that.
##
## A tower belongs to one formation at a time. When a new tower completes
## several shapes, recipes earlier in the list win, and take towers from
## formations further down it. The newest tower that can be a core becomes it,
## so the player picks the core by placing it last.

signal formed(formation: Formation)
signal broken(formation: Formation)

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
## Height of the ribbons' arc, in cells.
@export var ribbon_arc: float = 0.35
## Width of the ribbons, in cells.
@export var ribbon_width: float = 0.08

## The zoom the ribbons were last laid at.
var _ribbon_zoom := 0.0
var formations: Array[Formation] = []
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


## Breaks formations that no longer hold, then forms any new ones.
func update() -> void:
	for formation in formations.duplicate():
		if not _holds(formation):
			_break(formation)
	for recipe in recipes:
		var cores := _takeable_towers(recipe)
		# Newest first, so the tower placed last becomes the core.
		cores.reverse()
		for core in cores:
			# An earlier match this round may have taken it.
			if not can_take(core, recipe) or not is_kind(core, recipe.core_scene) \
					or core.level < recipe.min_member_level:
				continue
			var formation := _match(recipe, core)
			if formation != null:
				for member in formation.members():
					if member.formation != null:
						_break(member.formation)
				_form(formation)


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


## Tries `recipe` with its core on `core`, in every orientation. Returns the
## formation (not yet formed) or null.
func _match(recipe: FormationRecipe, core: Tower) -> Formation:
	for orientation in ORIENTATIONS:
		var formation := Formation.new()
		formation.recipe = recipe
		formation.core = core
		var matched := faces(core, recipe.core_facing, orientation)
		for slot in recipe.slots:
			var hex := core.cell + orient(slot.offset, orientation)
			if not matched or not _fits(slot, hex, formation, orientation):
				matched = false
				break
		if matched:
			return formation
	return null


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


## Starts a formation: every tower keeps working; the combo joins them.
func _form(formation: Formation) -> void:
	for member in formation.members():
		member.formation = formation
	var effect := formation.recipe.link_scene.instantiate() as ComboEffect
	effect.formation = formation
	formation.effect = effect
	add_child(effect)
	if formation.recipe.show_ribbons:
		for feeder in formation.feeders:
			var ribbon := Ribbon.new()
			add_child(ribbon)
			effect.triggered.connect(ribbon.pulse)
			formation.ribbons.append(ribbon)
		_lay_ribbons(formation)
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


## Runs a formation's ribbons from each feeder's muzzle to the core's.
func _lay_ribbons(formation: Formation) -> void:
	var core := formation.core
	var length := formation.core.cell_length
	for i in formation.ribbons.size():
		formation.ribbons[i].build(formation.feeders[i].muzzle_position(), core.muzzle_position(),
				ribbon_arc * length, ribbon_width * length)


## Towers change size with the zoom, and the ribbons' ends with them.
func _process(_delta: float) -> void:
	if is_equal_approx(_ribbon_zoom, ZoomScale.view_distance):
		return
	_ribbon_zoom = ZoomScale.view_distance
	for formation in formations:
		_lay_ribbons(formation)


func _break(formation: Formation) -> void:
	formation.effect.stop()
	formation.effect.queue_free()
	for ribbon in formation.ribbons:
		ribbon.queue_free()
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
		var formation := _match(recipe, core) if recipes.has(recipe) and core != null \
				and can_take(core, recipe) else null
		if formation == null:
			continue
		_form(formation)
		if formation.effect is ChargedCombo:
			(formation.effect as ChargedCombo).charge = saved["charge"]
	update()
