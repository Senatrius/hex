class_name Tower
extends Node3D
## Shoots enemies standing in its target cells (see TargetPattern), in its
## target_order (furthest along the road first, unless the player says so). Each kind of tower is a
## scene with this script, its own numbers and its own look, such as
## tower.tscn and cannon_tower.tscn. Towers that attack some other way than
## firing projectiles extend this script and override _attack() (see
## FlameTower, ChainTower, SprayerTower).

## Emitted once per shot, however many targets the shot has.
signal fired
## Emitted after level_up().
signal levelled_up

## What a tower can be built on.
enum Ground {
	## Free land (the usual).
	LAND,
	## Free water: no road (bridges), no site.
	WATER,
}

## Every tower is in this group.
const GROUP := &"towers"
## Laid over a tower that is knocked out.
const OUT_OVERLAY: Material = preload("res://resources/towers/knocked_out.tres")

## Shown on the build button.
@export var display_name: String = "Tower"
## Gold it takes to build.
@export var cost: int = 10
## White shape on its token on the strategy map.
@export var map_icon: Texture2D
@export var projectile_scene: PackedScene = preload("res://scenes/projectile.tscn")
## The cells it shoots into. Directional patterns point the way the tower
## faces.
@export var pattern: TargetPattern
## Which enemy in its cells it goes for first. The player can change it.
@export var target_order: TargetOrder.Rule = TargetOrder.Rule.FIRST
@export var damage: float = 4.0
## The kind of damage it does (see Damage): enemies may be weak to it or
## resist it.
@export var damage_type: Damage.Type = Damage.Type.PIERCE
## Seconds between shots.
@export var fire_interval: float = 0.8
## Projectiles each shot fires, each at a different enemy, best first. With
## fewer enemies in range the spare ones go round again from the best.
@export var targets_per_shot: int = 1
## Radius around where a shot lands that takes damage, in cells. 0 hurts only
## the target.
@export var splash_cells: float = 0.0
## Where projectiles leave the tower, above its base.
@export var muzzle_height: float = 0.85
## Turned to face each target as it fires. Optional. Its forward is -Z.
@export var turret: Node3D

@export_group("Model")
## How big it's drawn at each zoom. It resizes the nodes directly under the
## tower in its scene (particles are only moved), never the tower itself, so
## effects that show its reach keep their size.
@export var zoom_scale: ZoomScale = preload("res://resources/zoom_scales/tower.tres")
## Where shots, ropes and tracers start: a Marker3D on the
## model, usually under the turret so it swings with it. None: muzzle_height
## above the tower's base.
@export var muzzle: Node3D
## Plays fire_animation each time the tower attacks, if set and it has one.
@export var animation_player: AnimationPlayer
@export var fire_animation: StringName = &"fire"
@export_group("")

## The cell it stands on. Set with place().
var cell := HexGrid.NO_HEX
## Which of HexGrid.DIRECTIONS it faces (0 to 5). Set with place().
var facing := 0
## Distance between neighbouring cell centres, in world units. Set by whoever
## places the tower, to scale splash.
var cell_length := 1.0
## The map's grid and the map's global transform (grid positions are in map
## space), for towers that draw on cells. Set by whoever places the tower,
## before it enters the tree.
var grid: HexGrid
var map_transform := Transform3D.IDENTITY
## The road, for towers whose cells follow it. Set like `grid`.
var road: RoadNetwork
## A dormant tower does not shoot (it is being sold).
var dormant := false
## Where it can be built. Towers may add their own conditions with
## can_stand_at().
@export var ground: Ground = Ground.LAND
## Whether it can hit flying enemies (see Enemy.flying). Ground-bound towers
## (sprayers, rollers) can't, and their splash passes under them too.
@export var hits_fliers: bool = true

@export_group("Levels")
## How it levels up (see TowerLevels); none means it can't.
@export var levels: TowerLevels
## The chance a shot is a critical hit (0 = never; upgrades raise it).
@export_range(0.0, 1.0, 0.05) var crit_chance: float = 0.0
## What a critical hit multiplies the shot's damage by.
@export var crit_multiplier: float = 3.0
## How much faster it fires once it has been shooting for spin_up_seconds, as
## a share of its rate (1 = twice as fast; 0 = never). It slows down again
## when it has nothing to shoot.
@export_range(0.0, 5.0, 0.05) var spin_up: float = 0.0
@export var spin_up_seconds: float = 4.0
## Cells its pattern reaches beyond the pattern's own reach (upgrades raise
## it). Towers that work out their cells themselves may use it their own way.
@export_range(-3, 6) var extra_reach: int = 0
@export_group("")

## The formation the tower belongs to, or null.
var formation: Formation
## The enemy it goes for before any other while it can hit it, whatever its
## target_order (a combo's doing).
var focus: Enemy
## Changes to how it shoots, from rewards (see TowerMod). Add with add_mod().
var mods: Array[TowerMod] = []

## Its level, from 1. Raise with level_up().
var level := 1:
	set(value):
		level = value
		tally.level = value
## What it has done so far.
var tally := TowerTally.new()
## The upgrades picked at milestone levels, in order.
var perks: Array[TowerPerk] = []
## Stat changes from the region the tower stands in (see RegionEffects),
## made after level growth and perks, and what they are for the player.
var region_changes: Array[StatChange] = []
var region_note := ""
## Stat changes from anything else outside the tower, by where they come from
## (see set_outside_changes()).
var _outside_changes: Dictionary[StringName, Array] = {}
## How many shots in a row it has fired at each enemy it is shooting now
## (instance id → shots), for mods that reward staying on a target.
var _focus: Dictionary[int, int] = {}
## Gold spent levelling it up (refunded like its build cost when sold).
var invested := 0
## Seconds it is still knocked out for (see knock_out()).
var _out_left := 0.0
## Whether the last shot_damage() rolled a critical hit.
var last_shot_crit := false

var _cooldown := 0.0
## How far it has sped up, 0 to 1 (see spin_up).
var _spin := 0.0
## Stat values before levels and upgrades (property → value), kept from the
## first time they were changed.
var _base: Dictionary[StringName, Variant] = {}
var _base_pattern: TargetPattern
## `pattern` with extra_reach added (made when needed; see reach_pattern()).
var _reached: TargetPattern
var _level_badge: Label3D
## The scene's own nodes, and how high they reach at scale 1.
var _model_parts: Array[Node3D] = []
var _model_top := 0.0
var _scaler: ZoomScaler
## The cells it shoots into, for quick lookups.
var _targets: Dictionary[Vector2i, bool] = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		# Before anything adds effects of its own.
		for child in get_children():
			if child is Node3D:
				_model_parts.append(child)
				_model_top = maxf(_model_top, _top_of(child, Transform3D.IDENTITY))


## How high the meshes in and under `node` reach.
static func _top_of(node: Node3D, above: Transform3D) -> float:
	var at := above * node.transform
	var top := 0.0
	var mesh := node as MeshInstance3D
	if mesh != null and mesh.mesh != null:
		top = (at * mesh.mesh.get_aabb()).end.y
	for child in node.get_children():
		if child is Node3D:
			top = maxf(top, _top_of(child, at))
	return top


func _ready() -> void:
	_scaler = ZoomScaler.new(zoom_scale)
	add_child(_scaler)
	for part in _model_parts:
		if part.top_level:
			continue
		var is_particles := part is CPUParticles3D or part is GPUParticles3D
		_scaler.track(part, Vector3.ZERO,
				ZoomScaler.Mode.MOVE if is_particles else ZoomScaler.Mode.RESIZE)
	add_to_group(GROUP)
	if animation_player != null:
		fired.connect(_play_fire_animation)


## Where its shots start, in world space (see muzzle).
func muzzle_position() -> Vector3:
	if muzzle != null and muzzle.is_inside_tree():
		return muzzle.global_position
	var size := _scaler.factor() if _scaler != null else 1.0
	return global_transform * (Vector3.UP * muzzle_height * size)


func _play_fire_animation() -> void:
	if animation_player.has_animation(fire_animation):
		animation_player.stop()
		animation_player.play(fire_animation)


## Gives the tower `mod`, once.
func add_mod(mod: TowerMod) -> void:
	if not mods.has(mod):
		mods.append(mod)


## Takes `mod` away again (a combo that gave it broke up, say).
func remove_mod(mod: TowerMod) -> void:
	mods.erase(mod)


## Projectiles each shot fires: targets_per_shot plus what mods add.
func shots_per_volley() -> int:
	var shots := targets_per_shot
	for mod in mods:
		shots += mod.extra_targets()
	return shots


## Stands the tower on `hex`, facing HexGrid.DIRECTIONS[p_facing], and works
## out the cells it covers. Positioning the node is up to the caller; set
## `grid` and `road` first for towers whose cells depend on them.
func place(hex: Vector2i, p_facing: int = 0) -> void:
	cell = hex
	facing = posmod(p_facing, 6)
	_refresh_targets()


## The cells this tower shoots into (some may be off the map).
func target_cells() -> Array[Vector2i]:
	return covered_cells_at(cell, facing)


## The cells it would shoot into standing on `hex` facing `p_facing`: its
## pattern's. Towers whose cells depend on the terrain or the road override
## this (it is also asked of an unplaced template, for the placing preview, with
## `grid` and `road` set).
func covered_cells_at(hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	return cells_covered(reach_pattern(), hex, p_facing)


## Its pattern, reaching extra_reach cells further.
func reach_pattern() -> TargetPattern:
	if pattern == null or extra_reach == 0:
		return pattern
	if _reached == null or _reached.resource_name != _reach_key():
		_reached = pattern.duplicate() as TargetPattern
		# Less reach (a region's) never takes it below one cell past what it
		# skips.
		_reached.reach = maxi(pattern.reach + extra_reach, pattern.skip + 1)
		_reached.resource_name = _reach_key()
	return _reached


func _reach_key() -> String:
	return "%d+%d" % [pattern.get_instance_id(), extra_reach]


## Its own conditions for standing on `hex` facing `p_facing`, on top of the
## builder's (free `ground`, no open end pointing there). Asked of a template.
func can_stand_at(_hex: Vector2i, _p_facing: int) -> bool:
	return true


## How the placing hint describes where it can go ("a free land hex").
func placement_hint() -> String:
	return "a free water hex" if ground == Ground.WATER else "a free land hex"


## Has every tower work out its cells again (a LookoutPoint was put up, say).
static func refresh_all(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		(node as Tower)._refresh_targets()


## Works out the covered cells again (towers whose cells follow the road call
## this when it changes).
func _refresh_targets() -> void:
	_targets.clear()
	for hex_covered in target_cells():
		_targets[hex_covered] = true
	_targets_changed()


## Called after its target cells are worked out again, for towers that draw
## on them or size effects to them.
func _targets_changed() -> void:
	pass


## The cells `pattern` covers from a tower on `hex` facing `p_facing`.
static func cells_covered(p_pattern: TargetPattern, hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if p_pattern == null:
		return cells
	for offset in p_pattern.offsets(p_facing):
		cells.append(hex + offset)
	return cells


## Where `hex`'s centre is, in global space, on the ground (or on the road,
## with `on_road`). Needs `grid`.
## Where the road cell `spot` is, in the space towers live in (see
## map_transform): on its deck if it is a bridge deck.
func road_cell_position(spot: RoadSpot) -> Vector3:
	if road != null and spot is RoadNetwork.Cell:
		# Where the road runs through the cell (it curves at turns).
		return map_transform * road.road_point(spot as RoadNetwork.Cell)
	var at := grid.axial_to_world(spot.hex)
	at.y = spot.height(grid, Vector2(at.x, at.z))
	return map_transform * at


func cell_position(hex: Vector2i, on_road: bool = false) -> Vector3:
	var spot := grid.axial_to_world(hex)
	var flat := Vector2(spot.x, spot.z)
	var level := maxi(grid.get_height(hex), 0)
	spot.y = grid.road_y(flat, level) if on_road else grid.surface_y(flat, level)
	return map_transform * spot


## Puts it out of action for `seconds`: it doesn't shoot, and shows it.
func knock_out(seconds: float) -> void:
	if not is_out():
		_show_out(true)
	_out_left = maxf(_out_left, seconds)


func is_out() -> bool:
	return _out_left > 0.0


func _show_out(on: bool) -> void:
	for part in _model_parts:
		for node in [part] + part.find_children("*", "MeshInstance3D", true, false):
			if node is MeshInstance3D:
				node.material_overlay = OUT_OVERLAY if on else null


func _physics_process(delta: float) -> void:
	if is_out():
		_out_left -= delta
		if not is_out():
			_show_out(false)
	_cooldown -= delta
	if spin_up > 0.0:
		# Still counting down from a shot: it is shooting.
		var pace := delta / maxf(spin_up_seconds, 0.05)
		_spin = clampf(_spin + (pace if _cooldown > -delta else -pace), 0.0, 1.0)
	# Sold or replaced: it goes at the end of the frame and must not fire first.
	if _cooldown > 0.0 or is_queued_for_deletion():
		return
	if not dormant and not is_out() and _attack():
		# Carry over the time the tick overshot by, so it fires at its real
		# rate at any tick rate (at most once a tick).
		var reload := _reload_seconds()
		_cooldown = maxf(_cooldown + reload, 0.0)
		tally.shot(reload)
		fired.emit()
	else:
		# Nothing to shoot: ready at once when something comes, no burst.
		_cooldown = 0.0


## Seconds until its next shot, asked right after it has shot.
func _reload_seconds() -> float:
	return fire_interval / (1.0 + spin_up * _spin)


## Makes one attack if there is anything to attack, and returns whether it
## did. This one fires shots_per_volley() projectiles, each at a different
## target if there are enough.
func _attack() -> bool:
	var shots := shots_per_volley()
	var targets := find_targets(shots)
	if targets.is_empty():
		return false
	for i in shots:
		_fire(targets[i % targets.size()])
	_note_shots(targets)
	return true


## Whether target_order means anything to it: not for towers that hit all of
## their cells or act on the road.
func chooses_targets() -> bool:
	return true


## Shots in a row it has fired at `enemy` so far.
func shots_in_a_row(enemy: Enemy) -> int:
	return _focus.get(enemy.get_instance_id(), 0)


## Call after a shot at `targets`: counts it for them and forgets the rest.
func _note_shots(targets: Array[Enemy]) -> void:
	var focus: Dictionary[int, int] = {}
	for enemy in targets:
		if is_instance_valid(enemy):
			focus[enemy.get_instance_id()] = shots_in_a_row(enemy) + 1
	_focus = focus


## Whether it can go up another level.
func can_level_up() -> bool:
	return levels != null and level < levels.max_level


## The gold the next level costs, or -1 at the top.
func level_up_cost() -> int:
	return levels.cost_to_level_up(level, cost) if can_level_up() else -1


## The upgrades to pick one of at the next level, or none if the next level is
## a plain one.
func next_choices() -> Array[TowerPerk]:
	if not can_level_up():
		return []
	var milestone := levels.milestone_at(level + 1)
	if milestone == null:
		return []
	return milestone.choices.filter(func(perk: TowerPerk) -> bool:
		return perk.needs == null or perks.has(perk.needs))


## Goes up a level, taking `perk` when the next level is a milestone (it must
## be one of next_choices(); a plain level takes none). It doesn't pay: whoever
## calls it does (TowerBuilder.level_up()). Returns whether it went up.
func level_up(perk: TowerPerk = null) -> bool:
	if not can_level_up():
		return false
	var choices := next_choices()
	if (choices.is_empty() and perk != null) or (not choices.is_empty() and not choices.has(perk)):
		return false
	invested += level_up_cost()
	level += 1
	if perk != null:
		perks.append(perk)
		if perk.mod != null:
			add_mod(perk.mod)
	apply_upgrades()
	_update_level_badge()
	levelled_up.emit()
	return true


## Sets its stats from their base values, level growth and the upgrades
## taken, in that order. Safe to call again.
func apply_upgrades() -> void:
	var properties: Array[StringName] = []
	if levels != null:
		for growth in levels.growth:
			if not properties.has(growth.property):
				properties.append(growth.property)
	for perk in perks:
		for change in perk.changes:
			if not properties.has(change.property):
				properties.append(change.property)
	# Stats the region took away or gave last time must go back too.
	for property in _base:
		if not properties.has(property):
			properties.append(property)
	var outside: Array[StatChange] = region_changes.duplicate()
	for source in _outside_changes:
		outside.append_array(_outside_changes[source])
	for change in outside:
		if not properties.has(change.property):
			properties.append(change.property)
	for property in properties:
		if not _base.has(property):
			_base[property] = get(property)
		var value: Variant = _base[property]
		if levels != null:
			for growth in levels.growth:
				if growth.property == property:
					value = growth.apply(value, level)
		for perk in perks:
			for change in perk.changes:
				if change.property == property:
					value = change.apply(value)
		for change in outside:
			if change.property == property:
				value = change.apply(value)
		set(property, value)
	for perk in perks:
		for property in perk.swaps:
			set(property, perk.swaps[property])
	var upgraded_pattern: TargetPattern = null
	for perk in perks:
		if perk.pattern != null:
			upgraded_pattern = perk.pattern
	if upgraded_pattern != null or _base_pattern != null:
		if _base_pattern == null:
			_base_pattern = pattern
		pattern = upgraded_pattern if upgraded_pattern != null else _base_pattern
	# Reach, pattern or a tower's own stats may have moved its cells.
	if cell != HexGrid.NO_HEX:
		_refresh_targets()


## Sets the changes the region it stands in makes (see RegionEffects), and
## what they are for the player, and works its stats out again.
func set_region(changes: Array[StatChange], note: String) -> void:
	region_changes = changes
	region_note = note
	apply_upgrades()


## Sets the stat changes `source` makes to it (an empty array for none any
## more), replacing its earlier ones, and works its stats out again.
func set_outside_changes(source: StringName, changes: Array[StatChange]) -> void:
	if changes == _outside_changes.get(source, [] as Array[StatChange]):
		return
	if changes.is_empty():
		_outside_changes.erase(source)
	else:
		_outside_changes[source] = changes
	apply_upgrades()


## Whether `source` makes any (see set_outside_changes()).
func has_outside_changes(source: StringName) -> bool:
	return _outside_changes.has(source)


## A small "Lv N" over the tower once it has gone up a level (placeholder).
func _update_level_badge() -> void:
	if level <= 1:
		if _level_badge != null:
			_level_badge.visible = false
		return
	if _level_badge == null:
		_level_badge = Label3D.new()
		_level_badge.name = "LevelBadge"
		_level_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_level_badge.no_depth_test = true
		# The same size on screen at any zoom (towers are small next to cells).
		_level_badge.fixed_size = true
		_level_badge.font_size = 28
		_level_badge.outline_size = 8
		_level_badge.pixel_size = 0.0012
		_level_badge.position = Vector3(0.0, _model_top * 1.1, 0.0)
		add_child(_level_badge)
		_scaler.track(_level_badge, Vector3.ZERO, ZoomScaler.Mode.MOVE)
	_level_badge.visible = true
	_level_badge.text = "Lv %d" % level
	# Gold once it has picked an upgrade.
	_level_badge.modulate = Color(1.0, 0.85, 0.3) if not perks.is_empty() else Color.WHITE


## The damage one shot does to `target`: `damage`, times its mods'
## multipliers, times crit_multiplier on a critical hit (see last_shot_crit).
func shot_damage(target: Enemy) -> float:
	var amount := damage * damage_factor_against(target)
	last_shot_crit = crit_chance > 0.0 and randf() < crit_chance
	if last_shot_crit:
		amount *= crit_multiplier
	return amount


## Its numbers now, for the panel: [name, value] each. Subclasses add theirs.
func stat_rows() -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	if damage > 0.0:
		rows.append(["Damage", _short(damage)])
	rows.append(["Fire rate", _per_second(fire_interval)])
	if spin_up > 0.0:
		rows.append(["At full speed", _per_second(fire_interval / (1.0 + spin_up))])
	var shots := shots_per_volley()
	if shots > 1:
		rows.append(["Targets at once", str(shots)])
	if crit_chance > 0.0:
		rows.append(["Critical hits", "%d%%, ×%s damage" % [roundi(crit_chance * 100.0), _short(crit_multiplier)]])
	return rows


## A sentence on what it does that numbers can't say, or empty.
func stat_note() -> String:
	return ""


static func _per_second(interval: float) -> String:
	return "%s per second" % _short(1.0 / maxf(interval, 0.001))


static func _short(value: float) -> String:
	return str(snappedf(value, 0.01 if absf(value) < 10.0 else 0.1))


## Up to `count` living enemies in its target cells: those that draw fire
## first, then by its target_order.
func find_targets(count: int) -> Array[Enemy]:
	var in_range := enemies_in_range()
	if in_range.size() < 2:
		return in_range.slice(0, count)
	in_range.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		if a.draws_fire != b.draws_fire:
			return a.draws_fire
		return TargetOrder.comes_first(target_order, a, b, global_position))
	if is_instance_valid(focus) and in_range.has(focus):
		in_range.erase(focus)
		in_range.push_front(focus)
	return in_range.slice(0, count)


## Every living enemy standing in its target cells, in no particular order.
func enemies_in_range() -> Array[Enemy]:
	var in_range: Array[Enemy] = []
	if _targets.is_empty() or not is_inside_tree():
		return in_range
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and _targets.has(enemy.cell) and not enemy.is_hidden() \
				and (hits_fliers or not enemy.flying):
			in_range.append(enemy)
	return in_range


## What its mods multiply its damage against `target` by.
func damage_factor_against(target: Enemy) -> float:
	var factor := 1.0
	for mod in mods:
		factor *= mod.damage_multiplier(self, target)
	return factor


## Turns the turret (if any) to face `target` (combos aim their towers too).
func aim_at(target: Enemy) -> void:
	_aim_at(target)


## Turns the turret (if any) to face `target`.
func _aim_at(target: Enemy) -> void:
	if turret != null:
		var ahead := target.global_position - turret.global_position
		ahead.y = 0.0
		if ahead.length_squared() > 0.0001:
			turret.global_basis = Basis.looking_at(ahead) * Basis.from_scale(turret.scale)


## Fires one projectile at `target`, and returns it.
func _fire(target: Enemy) -> Projectile:
	_aim_at(target)
	var projectile := projectile_scene.instantiate() as Projectile
	# A sibling, not a child, so it does not move with the tower.
	get_parent().add_child(projectile)
	projectile.global_position = muzzle_position()
	projectile.cell_length = cell_length
	if not mods.is_empty():
		projectile.landed.connect(_on_shot_landed)
	projectile.damage_type = damage_type
	projectile.source = tally
	projectile.hits_fliers = hits_fliers
	projectile.launch(target, shot_damage(target), splash_cells * cell_length)
	return projectile


func _on_shot_landed(point: Vector3) -> void:
	for mod in mods:
		mod.on_shot_landed(self, point)


func save_state() -> Dictionary:
	return {
		"scene": scene_file_path,
		"hex": cell,
		"facing": facing,
		"level": level,
		"perks": perks.map(func(perk: TowerPerk) -> String: return perk.display_name),
		"invested": invested,
		"target_order": target_order,
		"tally": tally.save_state(),
	}


## Takes a tower just placed where it was in `state` (its spot is
## TowerBuilder's to restore) up to the same level and upgrades.
func load_state(state: Dictionary) -> void:
	var names: Array = state["perks"]
	while level < state["level"] and can_level_up():
		var choices := next_choices()
		var taken: TowerPerk = null
		if not choices.is_empty():
			var found := choices.find_custom(func(perk: TowerPerk) -> bool:
				return names.has(perk.display_name))
			# Renamed or gone since: the first one instead.
			taken = choices[maxi(found, 0)]
		level_up(taken)
	invested = state["invested"]
	target_order = state["target_order"]
	# Saves from before there were any have none.
	if state.has("tally"):
		tally.load_state(state["tally"])
