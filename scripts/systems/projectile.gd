class_name Projectile
extends Node3D

signal landed(point: Vector3)

## Cells per second.
@export var speed: float = 5.0
## Spawned where it lands, for example a burst. Optional. If the scene has a
## `radius` property, it gets the splash radius.
@export var impact_scene: PackedScene

## Whether flying through a flamethrower's flames sets it alight. It then
## sets what it hits on fire.
@export var catches_fire: bool = false
## Seconds what it hits burns for then. How hot is up to the flames.
@export var burn_seconds: float = 3.0
## Shown while it is alight. Optional.
@export var flame: Node3D

const FLAMES := &"flames"

var damage := 0.0
var damage_type: Damage.Type = Damage.Type.PIERCE
var source: TowerTally
var hits_fliers := true
## How big it's drawn at each zoom. Its splash stays the same.
@export var zoom_scale: ZoomScale = preload("res://resources/zoom_scales/projectile.tres")
var cell_length := 1.0
var splash_radius := 0.0

var _heat := 0.0
var _target: Enemy
var _aim := Vector3.ZERO


func _ready() -> void:
	if flame != null:
		flame.visible = false
	if zoom_scale != null:
		scale *= zoom_scale.factor()


func launch(target: Enemy, p_damage: float, p_splash_radius: float = 0.0) -> void:
	_target = target
	damage = p_damage
	splash_radius = p_splash_radius
	_aim = target.aim_point()


func _physics_process(delta: float) -> void:
	if catches_fire and _heat <= 0.0:
		_pass_flames()
	if _target_alive():
		_aim = _target.aim_point()
	var to_aim := _aim - global_position
	var step := speed * cell_length * delta
	if to_aim.length() <= step:
		_land(_aim)
		return
	var motion := to_aim.normalized() * step
	global_position += motion
	_face(motion)


func _pass_flames() -> void:
	for node in get_tree().get_nodes_in_group(FLAMES):
		_heat = node.call(&"heat_at", global_position)
		if _heat > 0.0:
			if flame != null:
				flame.visible = true
			return


func _face(motion: Vector3) -> void:
	if motion.length_squared() > 0.0000001 \
			and absf(motion.normalized().y) < 0.999:
		look_at(global_position + motion, Vector3.UP)


func _land(point: Vector3) -> void:
	if splash_radius > 0.0:
		for enemy in Enemy.near(point, splash_radius):
			if hits_fliers or not enemy.flying:
				enemy.take_damage(damage, damage_type, true, source)
	elif _target_alive():
		if _heat > 0.0:
			_target.ignite(_heat, burn_seconds, true)
		_target.take_damage(damage, damage_type, true, source)
	if impact_scene != null:
		var impact := impact_scene.instantiate()
		if "radius" in impact:
			impact.radius = splash_radius
		get_parent().add_child(impact)
		impact.global_position = point
	landed.emit(point)
	queue_free()


func _target_alive() -> bool:
	return is_instance_valid(_target) and _target.is_alive()
