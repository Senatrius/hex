class_name Tower
extends Node3D

signal fired
signal levelled_up
signal struck(enemy: Enemy)

enum Ground {
	LAND,
	WATER,
}

const GROUP := &"towers"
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
@export_group("")

var cell := HexGrid.NO_HEX
var facing := 0
var cell_length := 1.0
var grid: HexGrid
var map_transform := Transform3D.IDENTITY
var road: RoadNetwork
var dormant := false
var lent_cells: Callable
## Where it can be built. Towers may add their own conditions with
## can_stand_at().
@export var ground: Ground = Ground.LAND
## Whether it can hit flying enemies (see Enemy.flying). Ground-bound towers
## (sprayers, rollers) can't, and their splash passes under them too.
@export var hits_fliers: bool = true
## The other hexes it stands on, seen from its main one, when it faces the hex
## at (0, 1). It turns round its main hex, and its reach is measured from there.
@export var footprint: Array[Vector2i] = []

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

var formation: Formation
var focus: Enemy
var mods: Array[TowerMod] = []

var level := 1:
	set(value):
		level = value
		tally.level = value
var tally := TowerTally.new()
var perks: Array[TowerPerk] = []
var _outside_changes: Dictionary[StringName, Array] = {}
var _focus: Dictionary[int, int] = {}
var invested := 0
var _out_left := 0.0
var last_shot_crit := false

var _cooldown := 0.0
var _spin := 0.0
var _base: Dictionary[StringName, Variant] = {}
var _base_pattern: TargetPattern
var _reached: TargetPattern
var _level_badge: Label3D
var _model_parts: Array[Node3D] = []
var _model_top := 0.0
var _scaler: ZoomScaler
var _targets: Dictionary[Vector2i, bool] = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		for child in get_children():
			if child is Node3D:
				_model_parts.append(child)
				_model_top = maxf(_model_top, _top_of(child, Transform3D.IDENTITY))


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


func muzzle_position() -> Vector3:
	if muzzle != null and muzzle.is_inside_tree():
		return muzzle.global_position
	var size := _scaler.factor() if _scaler != null else 1.0
	return global_transform * (Vector3.UP * muzzle_height * size)


func add_mod(mod: TowerMod) -> void:
	if not mods.has(mod):
		mods.append(mod)


func remove_mod(mod: TowerMod) -> void:
	mods.erase(mod)


func shots_per_volley() -> int:
	var shots := targets_per_shot
	for mod in mods:
		shots += mod.extra_targets()
	return shots


func place(hex: Vector2i, p_facing: int = 0) -> void:
	cell = hex
	facing = posmod(p_facing, 6)
	_refresh_targets()


func target_cells() -> Array[Vector2i]:
	return lent_cells.call() if lent_cells.is_valid() else covered_cells_at(cell, facing)


func lend_cells(cells: Callable) -> void:
	lent_cells = cells
	_refresh_targets()


func covered_cells_at(hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	return cells_covered(reach_pattern(), hex, p_facing)


func reach_pattern() -> TargetPattern:
	if pattern == null or extra_reach == 0:
		return pattern
	if _reached == null or _reached.resource_name != _reach_key():
		_reached = pattern.duplicate() as TargetPattern
		_reached.reach = maxi(pattern.reach + extra_reach, pattern.skip + 1)
		_reached.resource_name = _reach_key()
	return _reached


func _reach_key() -> String:
	return "%d+%d" % [pattern.get_instance_id(), extra_reach]


func hexes_at(hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	var all: Array[Vector2i] = [hex]
	for offset in footprint:
		all.append(hex + HexGrid.rotate(offset, p_facing))
	return all


func hexes() -> Array[Vector2i]:
	return hexes_at(cell, facing)


func distance_to(hex: Vector2i) -> int:
	return hexes().reduce(func(least: int, own: Vector2i) -> int:
		return mini(least, HexGrid.distance(own, hex)), 1 << 16)


func gap_to(other: Tower) -> int:
	return other.hexes().reduce(func(least: int, hex: Vector2i) -> int:
		return mini(least, distance_to(hex)), 1 << 16)


func is_turnable() -> bool:
	return not footprint.is_empty() or (pattern != null and pattern.is_directional())


func can_stand_at(_hex: Vector2i, _p_facing: int) -> bool:
	return true


func placement_hint() -> String:
	var kind := "water" if ground == Ground.WATER else "land"
	if footprint.is_empty():
		return "a free %s hex" % kind
	return "%d free %s hexes%s" % [footprint.size() + 1, kind,
			"" if ground == Ground.WATER else " with no cliff between them"]


static func refresh_all(tree: SceneTree) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		(node as Tower)._refresh_targets()


func _refresh_targets() -> void:
	_targets.clear()
	for hex_covered in target_cells():
		_targets[hex_covered] = true
	_targets_changed()


func _targets_changed() -> void:
	pass


static func cells_covered(p_pattern: TargetPattern, hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if p_pattern == null:
		return cells
	for offset in p_pattern.offsets(p_facing):
		cells.append(hex + offset)
	return cells


func road_cell_position(spot: RoadSpot) -> Vector3:
	if road != null and spot is RoadNetwork.Cell:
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
		var pace := delta / maxf(spin_up_seconds, 0.05)
		_spin = clampf(_spin + (pace if _cooldown > -delta else -pace), 0.0, 1.0)
	if _cooldown > 0.0 or is_queued_for_deletion():
		return
	if not dormant and not is_out() and _attack():
		var reload := _reload_seconds()
		_cooldown = maxf(_cooldown + reload, 0.0)
		tally.shot(reload)
		fired.emit()
	else:
		_cooldown = 0.0


func _reload_seconds() -> float:
	return fire_interval / (1.0 + spin_up * _spin)


func _attack() -> bool:
	var shots := shots_per_volley()
	var targets := find_targets(shots)
	if targets.is_empty():
		return false
	for i in shots:
		_fire(targets[i % targets.size()])
	_note_shots(targets)
	return true


func chooses_targets() -> bool:
	return true


func shots_in_a_row(enemy: Enemy) -> int:
	return _focus.get(enemy.get_instance_id(), 0)


func _note_shots(targets: Array[Enemy]) -> void:
	var focus: Dictionary[int, int] = {}
	for enemy in targets:
		if is_instance_valid(enemy):
			focus[enemy.get_instance_id()] = shots_in_a_row(enemy) + 1
	_focus = focus


func can_level_up() -> bool:
	return levels != null and level < levels.max_level


func level_up_cost() -> int:
	return levels.cost_to_level_up(level, cost) if can_level_up() else -1


func next_choices() -> Array[TowerPerk]:
	if not can_level_up():
		return []
	var milestone := levels.milestone_at(level + 1)
	if milestone == null:
		return []
	return milestone.choices.filter(func(perk: TowerPerk) -> bool:
		return perk.needs == null or perks.has(perk.needs))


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


func apply_upgrades() -> void:
	var properties: Array[StringName] = []
	if levels != null:
		properties.assign(levels.percent_per_level.keys())
	for perk in perks:
		for change in perk.changes:
			if not properties.has(change.property):
				properties.append(change.property)
	for property in _base:
		if not properties.has(property):
			properties.append(property)
	var outside: Array[StatChange] = []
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
			value = levels.grown(property, value, level)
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
	if cell != HexGrid.NO_HEX:
		_refresh_targets()


func set_outside_changes(source: StringName, changes: Array[StatChange]) -> void:
	if changes == _outside_changes.get(source, [] as Array[StatChange]):
		return
	if changes.is_empty():
		_outside_changes.erase(source)
	else:
		_outside_changes[source] = changes
	apply_upgrades()


func has_outside_changes(source: StringName) -> bool:
	return _outside_changes.has(source)


func _update_level_badge() -> void:
	if level <= 1:
		if _level_badge != null:
			_level_badge.visible = false
		return
	if _level_badge == null:
		_level_badge = FloatingText.tag("", Color.WHITE)
		_level_badge.name = "LevelBadge"
		_level_badge.position = Vector3(0.0, _model_top * 1.1, 0.0)
		add_child(_level_badge)
		_scaler.track(_level_badge, Vector3.ZERO, ZoomScaler.Mode.MOVE)
	_level_badge.visible = true
	_level_badge.text = "Lv %d" % level
	_level_badge.modulate = Color(1.0, 0.85, 0.3) if not perks.is_empty() else Color.WHITE


func shot_damage(target: Enemy) -> float:
	var amount := damage * damage_factor_against(target)
	last_shot_crit = crit_chance > 0.0 and randf() < crit_chance
	if last_shot_crit:
		amount *= crit_multiplier
	return amount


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


func stat_note() -> String:
	return ""


static func _per_second(interval: float) -> String:
	return "%s per second" % _short(1.0 / maxf(interval, 0.001))


static func _short(value: float) -> String:
	return str(snappedf(value, 0.01 if absf(value) < 10.0 else 0.1))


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


func enemies_in_range() -> Array[Enemy]:
	var in_range: Array[Enemy] = []
	if _targets.is_empty() or not is_inside_tree():
		return in_range
	for enemy in Enemy.all():
		if _targets.has(enemy.cell) and not enemy.is_hidden() \
				and (hits_fliers or not enemy.flying):
			in_range.append(enemy)
	return in_range


func damage_factor_against(target: Enemy) -> float:
	var factor := 1.0
	for mod in mods:
		factor *= mod.damage_multiplier(self, target)
	return factor


func _aim_at(target: Enemy) -> void:
	if turret != null:
		var ahead := target.global_position - turret.global_position
		ahead.y = 0.0
		if ahead.length_squared() > 0.0001:
			turret.global_basis = Basis.looking_at(ahead) * Basis.from_scale(turret.scale)


func _fire(target: Enemy) -> Projectile:
	_aim_at(target)
	var projectile := projectile_scene.instantiate() as Projectile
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


func load_state(state: Dictionary) -> void:
	var names: Array = state["perks"]
	while level < state["level"] and can_level_up():
		var choices := next_choices()
		var taken: TowerPerk = null
		if not choices.is_empty():
			var found := choices.find_custom(func(perk: TowerPerk) -> bool:
				return names.has(perk.display_name))
			taken = choices[maxi(found, 0)]
		level_up(taken)
	invested = state["invested"]
	target_order = state["target_order"]
	if state.has("tally"):
		tally.load_state(state["tally"])
