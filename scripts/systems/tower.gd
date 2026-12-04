class_name Tower
extends Node3D
## Shoots the enemy within range that is furthest along the road (the one
## closest to the camp). Each kind of tower is a scene with this script, its
## own numbers and its own look, such as tower.tscn and cannon_tower.tscn.

## Emitted once per shot, however many targets the shot has.
signal fired

## Shown on the build button.
@export var display_name: String = "Tower"
## Gold it takes to build.
@export var cost: int = 10
@export var projectile_scene: PackedScene = preload("res://scenes/projectile.tscn")
## Range in cells, measured from cell centre to cell centre.
@export var range_cells: float = 2.5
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

## The cell it stands on.
var cell := HexGrid.NO_HEX
## Distance between neighbouring cell centres, in world units. Set by whoever
## places the tower, to turn range_cells into a distance.
var cell_length := 1.0
## Set while the tower feeds a formation (or is its core, hidden under the
## formation's tower). A dormant tower does not shoot.
var dormant := false
## The formation the tower belongs to, or null.
var formation: Formation

var _cooldown := 0.0


func range_distance() -> float:
	return range_cells * cell_length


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


## Up to `count` living enemies in range, the ones with the least road left to
## walk first. Range is measured flat (ignoring height), so towers on high
## ground do not lose reach.
func find_targets(count: int) -> Array[Enemy]:
	var here := Vector2(global_position.x, global_position.z)
	var reach := range_distance()
	var in_range: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var there := Vector2(enemy.global_position.x, enemy.global_position.z)
		if here.distance_to(there) <= reach:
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
