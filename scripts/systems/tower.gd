class_name Tower
extends Node3D
## Shoots enemies standing in its target cells (see TargetPattern), the one
## furthest along the road (closest to the camp) first. Each kind of tower is a
## scene with this script, its own numbers and its own look, such as
## tower.tscn and cannon_tower.tscn.

## Emitted once per shot, however many targets the shot has.
signal fired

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
## Set while the tower feeds a formation (or is its core, hidden under the
## formation's tower). A dormant tower does not shoot.
var dormant := false
## The formation the tower belongs to, or null.
var formation: Formation

var _cooldown := 0.0
## The cells it shoots into, for quick lookups.
var _targets: Dictionary[Vector2i, bool] = {}


## Stands the tower on `hex`, facing HexGrid.DIRECTIONS[p_facing], and works
## out the cells it covers. Positioning the node is up to the caller.
func place(hex: Vector2i, p_facing: int = 0) -> void:
	cell = hex
	facing = posmod(p_facing, 6)
	_targets.clear()
	for hex_covered in target_cells():
		_targets[hex_covered] = true


## The cells this tower shoots into (some may be off the map).
func target_cells() -> Array[Vector2i]:
	return cells_covered(pattern, cell, facing)


## The cells `pattern` covers from a tower on `hex` facing `p_facing`.
static func cells_covered(p_pattern: TargetPattern, hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if p_pattern == null:
		return cells
	for offset in p_pattern.offsets(p_facing):
		cells.append(hex + offset)
	return cells


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if dormant or _cooldown > 0.0:
		return
	var targets := find_targets(targets_per_shot)
	if targets.is_empty():
		return
	for i in targets_per_shot:
		_fire(targets[i % targets.size()])
	_cooldown = fire_interval
	fired.emit()


## Up to `count` living enemies in its target cells, the ones with the least
## road left to walk first.
func find_targets(count: int) -> Array[Enemy]:
	var in_range: Array[Enemy] = []
	if _targets.is_empty():
		return in_range
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and _targets.has(enemy.cell):
			in_range.append(enemy)
	in_range.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.remaining_distance() < b.remaining_distance())
	return in_range.slice(0, count)


func _fire(target: Enemy) -> void:
	if turret != null:
		var facing := target.global_position - turret.global_position
		facing.y = 0.0
		if facing.length_squared() > 0.0001:
			turret.global_basis = Basis.looking_at(facing) * Basis.from_scale(turret.scale)
	var projectile := projectile_scene.instantiate() as Projectile
	# A sibling, not a child, so it does not move with the tower.
	get_parent().add_child(projectile)
	projectile.global_position = global_transform * (Vector3.UP * muzzle_height)
	projectile.cell_length = cell_length
	projectile.launch(target, damage, splash_cells * cell_length)
