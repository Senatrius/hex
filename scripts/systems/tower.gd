class_name Tower
extends Node3D
## Shoots enemies standing in its target cells (see TargetPattern), the one
## furthest along the road (closest to the camp) first. Each kind of tower is a
## scene with this script, its own numbers and its own look, such as
## tower.tscn and cannon_tower.tscn. Towers that attack some other way than
## firing projectiles extend this script and override _attack() (see
## FlameTower, ChainTower, MudTower).

## Emitted once per shot, however many targets the shot has.
signal fired

## What a tower can be built on.
enum Ground {
	## Free land (the usual).
	LAND,
	## Free water: no road (bridges), no site.
	WATER,
}

## Every tower is in this group, formation towers included.
const GROUP := &"towers"

## Shown on the build button.
@export var display_name: String = "Tower"
## Gold it takes to build.
@export var cost: int = 10
@export var projectile_scene: PackedScene = preload("res://scenes/projectile.tscn")
## The cells it shoots into. Directional patterns point the way the tower
## faces.
@export var pattern: TargetPattern
@export var damage: float = 4.0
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
## Set while the tower feeds a formation (or is its core, hidden under the
## formation's tower). A dormant tower does not shoot.
var dormant := false
## Where it can be built. Towers may add their own conditions with
## can_stand_at().
@export var ground: Ground = Ground.LAND

## The formation the tower belongs to, or null.
var formation: Formation
## Changes to how it shoots, from rewards (see TowerMod). Add with add_mod().
var mods: Array[TowerMod] = []

var _cooldown := 0.0
## The cells it shoots into, for quick lookups.
var _targets: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	add_to_group(GROUP)


## The tower that acts for this one: its MERGE formation's tower, or itself
## (also in a LINK formation, where every tower keeps acting).
func acting_tower() -> Tower:
	if formation != null and formation.tower != null:
		return formation.tower
	return self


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
	return cells_covered(pattern, hex, p_facing)


## Its own conditions for standing on `hex` facing `p_facing`, on top of the
## builder's (free `ground`, no open end pointing there). Asked of a template.
func can_stand_at(_hex: Vector2i, _p_facing: int) -> bool:
	return true


## How the placing hint describes where it can go ("a free land hex").
func placement_hint() -> String:
	return "a free water hex" if ground == Ground.WATER else "a free land hex"


## Works out the covered cells again (towers whose cells follow the road call
## this when it changes).
func _refresh_targets() -> void:
	_targets.clear()
	for hex_covered in target_cells():
		_targets[hex_covered] = true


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
func cell_position(hex: Vector2i, on_road: bool = false) -> Vector3:
	var spot := grid.axial_to_world(hex)
	var flat := Vector2(spot.x, spot.z)
	var level := maxi(grid.get_height(hex), 0)
	spot.y = grid.road_y(flat, level) if on_road else grid.surface_y(flat, level)
	return map_transform * spot


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if dormant or _cooldown > 0.0:
		return
	if _attack():
		_cooldown = fire_interval
		fired.emit()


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
	return true


## Up to `count` living enemies in its target cells: the ones its mods prefer
## (see TowerMod.prefers()) first, then the ones with the least road left to
## walk.
func find_targets(count: int) -> Array[Enemy]:
	var in_range := enemies_in_range()
	if mods.is_empty():
		in_range.sort_custom(func(a: Enemy, b: Enemy) -> bool:
			return a.remaining_distance() < b.remaining_distance())
	else:
		var preferred: Dictionary[Enemy, bool] = {}
		for enemy in in_range:
			preferred[enemy] = _is_preferred(enemy)
		in_range.sort_custom(func(a: Enemy, b: Enemy) -> bool:
			if preferred[a] != preferred[b]:
				return preferred[a]
			return a.remaining_distance() < b.remaining_distance())
	return in_range.slice(0, count)


## Every living enemy standing in its target cells, in no particular order.
func enemies_in_range() -> Array[Enemy]:
	var in_range: Array[Enemy] = []
	if _targets.is_empty() or not is_inside_tree():
		return in_range
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and _targets.has(enemy.cell):
			in_range.append(enemy)
	return in_range


## What its mods multiply its damage against `target` by.
func damage_factor_against(target: Enemy) -> float:
	var factor := 1.0
	for mod in mods:
		factor *= mod.damage_multiplier(self, target)
	return factor


func _is_preferred(enemy: Enemy) -> bool:
	for mod in mods:
		if mod.prefers(self, enemy):
			return true
	return false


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


func _fire(target: Enemy) -> void:
	_aim_at(target)
	var projectile := projectile_scene.instantiate() as Projectile
	# A sibling, not a child, so it does not move with the tower.
	get_parent().add_child(projectile)
	projectile.global_position = global_transform * (Vector3.UP * muzzle_height)
	projectile.cell_length = cell_length
	if not mods.is_empty():
		projectile.landed.connect(_on_shot_landed)
	projectile.launch(target, damage * damage_factor_against(target), splash_cells * cell_length)


func _on_shot_landed(point: Vector3) -> void:
	for mod in mods:
		mod.on_shot_landed(self, point)
