class_name LyingNet
extends Node3D
## A net left on the road: it catches everyone who walks into it, once each,
## until it falls apart. Its model is a disc of radius 1 on the ground.

const FADE_SECONDS := 0.5

var _tower: NetTower
var _left := 0.0
## Who it has caught already (enemy instance ids).
var _met: Dictionary[int, bool] = {}


## Lies at `point` for `seconds`, thrown by `tower`. Those `caught` as it
## landed aren't caught again.
func lie(tower: NetTower, point: Vector3, seconds: float, caught: Array[Enemy]) -> void:
	_tower = tower
	_left = seconds
	global_position = point
	var radius := tower.splash_cells * tower.cell_length
	scale = Vector3(radius, radius, radius)
	for enemy in caught:
		_met[enemy.get_instance_id()] = true


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 or not is_instance_valid(_tower) or _tower.is_queued_for_deletion():
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(self, "scale", scale * Vector3(1.0, 0.01, 1.0), FADE_SECONDS)
		tween.tween_callback(queue_free)
		return
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying \
				or _met.has(enemy.get_instance_id()):
			continue
		var gap := enemy.global_position - global_position
		if Vector2(gap.x, gap.z).length() > scale.x or absf(gap.y) > scale.x:
			continue
		_met[enemy.get_instance_id()] = true
		if enemy.cuts_nets:
			_left = 0.0
			return
		_tower.catch_late(enemy)
