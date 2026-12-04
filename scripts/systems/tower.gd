class_name Tower
extends Node3D
## Shoots the enemy within range that is furthest along the road (the one
## closest to the camp). Its look lives in tower.tscn.

@export var projectile_scene: PackedScene = preload("res://scenes/projectile.tscn")
## Range in cells, measured from cell centre to cell centre.
@export var range_cells: float = 2.5
@export var damage: float = 4.0
## Seconds between shots.
@export var fire_interval: float = 0.8
## Where projectiles leave the tower, above its base.
@export var muzzle_height: float = 0.85

## The cell it stands on.
var cell := HexGrid.NO_HEX
## Distance between neighbouring cell centres, in world units. Set by whoever
## places the tower, to turn range_cells into a distance.
var cell_length := 1.0

var _cooldown := 0.0


func range_distance() -> float:
	return range_cells * cell_length


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _cooldown > 0.0:
		return
	var target := find_target()
	if target != null:
		_fire(target)
		_cooldown = fire_interval


## The living enemy in range with the least road left to walk, or null. Range
## is measured flat (ignoring height), so towers on high ground do not lose reach.
func find_target() -> Enemy:
	var here := Vector2(global_position.x, global_position.z)
	var reach := range_distance()
	var best: Enemy = null
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var there := Vector2(enemy.global_position.x, enemy.global_position.z)
		if here.distance_to(there) > reach:
			continue
		if best == null or enemy.remaining_distance() < best.remaining_distance():
			best = enemy
	return best


func _fire(target: Enemy) -> void:
	var projectile := projectile_scene.instantiate() as Projectile
	# A sibling, not a child, so it does not move with the tower.
	get_parent().add_child(projectile)
	projectile.global_position = global_transform * (Vector3.UP * muzzle_height)
	projectile.launch(target, damage)
