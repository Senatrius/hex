class_name FormationSystem
extends Node3D
## Finds tower formations and runs them. Whenever a tower is built or sold, or
## the road changes, it checks every recipe. A completed MERGE shape turns its
## core into the recipe's tower, and the other towers go dormant and feed it
## through ribbons that pulse with each shot. A completed LINK shape (a combo)
## leaves every tower working and starts the recipe's ComboEffect; ribbons join
## the towers and pulse when the combo does something. Breaking the shape
## (selling one of its towers, say) undoes all of that.
##
## A tower belongs to one formation at a time. When a new tower completes
## several shapes, recipes earlier in the list win, and the newest tower that
## can be a core becomes it, so the player picks the core by placing it last.

signal formed(formation: Formation)
signal broken(formation: Formation)

## Rotations (0 to 5 steps clockwise) and mirroring a recipe is tried in.
const ORIENTATIONS := 12

@export var tower_builder: TowerBuilder
@export var recipes: Array[FormationRecipe] = [
	preload("res://resources/formations/volley.tres"),
	preload("res://resources/formations/tar_pit.tres"),
	preload("res://resources/formations/conductive_mud.tres"),
	preload("res://resources/formations/fire_arrows.tres"),
	preload("res://resources/formations/greek_fire.tres"),
	preload("res://resources/formations/rockslide.tres"),
	preload("res://resources/formations/mark.tres"),
]
## Height of the ribbons' arc, in cells.
@export var ribbon_arc: float = 0.35
## Width of the ribbons, in cells.
@export var ribbon_width: float = 0.08

## The zoom the ribbons were last laid at.
var _ribbon_zoom := 0.0
var formations: Array[Formation] = []


func _ready() -> void:
	tower_builder.tower_built.connect(func(_tower: Tower) -> void: update())
	tower_builder.tower_sold.connect(func(_tower: Tower) -> void: update())
	# A level-up may meet a recipe's min_member_level.
	tower_builder.tower_levelled.connect(func(_tower: Tower) -> void: update())
	tower_builder.road_builder.road_changed.connect(update)


## Breaks formations that no longer hold, then forms any new ones.
func update() -> void:
	for formation in formations.duplicate():
		if not _holds(formation):
			_break(formation)
	for recipe in recipes:
		var cores := _free_towers()
		# Newest first, so the tower placed last becomes the core.
		cores.reverse()
		for core in cores:
			# An earlier match this round may have taken it.
			if core.formation != null or not _is_kind(core, recipe.core_scene) \
					or core.level < recipe.min_member_level:
				continue
			var formation := _match(recipe, core)
			if formation != null:
				_form(formation)


## Towers in no formation, in the order they were built.
func _free_towers() -> Array[Tower]:
	var free: Array[Tower] = []
	for tower: Tower in tower_builder.towers.values():
		if tower.formation == null:
			free.append(tower)
	return free


## Tries `recipe` with its core on `core`, in every orientation. Returns the
## formation (not yet formed) or null.
func _match(recipe: FormationRecipe, core: Tower) -> Formation:
	for orientation in ORIENTATIONS:
		var formation := Formation.new()
		formation.recipe = recipe
		formation.core = core
		var matched := true
		for slot in recipe.slots:
			var hex := core.cell + _orient(slot.offset, orientation)
			if not _fits(slot, hex, formation):
				matched = false
				break
		if matched:
			return formation
	return null


## Whether `hex` satisfies `slot`, recording what it used in `formation`.
func _fits(slot: FormationSlot, hex: Vector2i, formation: Formation) -> bool:
	match slot.need:
		FormationSlot.Need.TOWER:
			var tower: Tower = tower_builder.towers.get(hex)
			if tower == null or tower.formation != null or tower in formation.feeders \
					or not _is_kind(tower, slot.tower_scene) \
					or tower.level < formation.recipe.min_member_level:
				return false
			formation.feeders.append(tower)
			return true
		_:
			if not _cell_meets(hex, slot.need):
				return false
			formation.cells[hex] = slot.need
			return true


func _cell_meets(hex: Vector2i, need: int) -> bool:
	match need:
		FormationSlot.Need.ROAD:
			return tower_builder.road_builder.network.has_cell(hex)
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
		if not _cell_meets(hex, formation.cells[hex]):
			return false
	return true


func _form(formation: Formation) -> void:
	if formation.recipe.mode == FormationRecipe.Mode.LINK:
		_link(formation)
		return
	var core := formation.core
	var tower := formation.recipe.result_scene.instantiate() as Tower
	# Facing the way the core faces, for directional formation towers.
	tower.place(core.cell, core.facing)
	tower.cell_length = core.cell_length
	tower.grid = core.grid
	tower.map_transform = core.map_transform
	tower.target_order = core.target_order
	add_child(tower)
	tower.global_transform = core.global_transform
	formation.tower = tower
	core.visible = false
	for member in formation.members():
		member.dormant = true
		member.formation = formation
	for feeder in formation.feeders:
		var ribbon := Ribbon.new()
		add_child(ribbon)
		tower.fired.connect(ribbon.pulse)
		formation.ribbons.append(ribbon)
	_lay_ribbons(formation)
	formations.append(formation)
	formed.emit(formation)


## Starts a LINK formation: every tower keeps working; the combo joins them.
func _link(formation: Formation) -> void:
	for member in formation.members():
		member.formation = formation
	var effect := formation.recipe.link_scene.instantiate() as ComboEffect
	effect.formation = formation
	formation.effect = effect
	add_child(effect)
	for feeder in formation.feeders:
		var ribbon := Ribbon.new()
		add_child(ribbon)
		effect.triggered.connect(ribbon.pulse)
		formation.ribbons.append(ribbon)
	_lay_ribbons(formation)
	formations.append(formation)
	formed.emit(formation)


## Runs a formation's ribbons from each feeder's muzzle to the core's.
func _lay_ribbons(formation: Formation) -> void:
	var core := formation.tower if formation.tower != null else formation.core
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
	if formation.tower != null:
		formation.tower.dormant = true
		formation.tower.queue_free()
	if formation.effect != null:
		formation.effect.stop()
		formation.effect.queue_free()
	for ribbon in formation.ribbons:
		ribbon.queue_free()
	for member in formation.members():
		if is_instance_valid(member):
			# A member being sold (freed at the end of the frame) stays dormant,
			# or it could fire once more first.
			member.dormant = member.is_queued_for_deletion()
			member.formation = null
			member.visible = true
	formations.erase(formation)
	broken.emit(formation)


static func _is_kind(tower: Tower, scene: PackedScene) -> bool:
	return scene == null or tower.scene_file_path == scene.resource_path


## `offset` turned `orientation % 6` steps clockwise, mirrored first when
## orientation is 6 or more.
static func _orient(offset: Vector2i, orientation: int) -> Vector2i:
	var mirrored := Vector2i(offset.y, offset.x) if orientation >= 6 else offset
	return HexGrid.rotate(mirrored, orientation % 6)
