class_name Projectile
extends Node3D
## Flies at an enemy and damages it on arrival. It keeps homing while the enemy
## lives; if the enemy dies first, it finishes its flight to the last spot it
## aimed at. With a splash radius it hurts every enemy near where it lands,
## otherwise only its target. Its look lives in projectile.tscn.

## Emitted where it lands (global space), just before it is freed.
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

## Whoever has flames in the air is in this group, with a method
## heat_at(point) -> damage per second things burn with there (0: no flames).
const FLAMES := &"flames"

var damage := 0.0
## Set by whoever fires it, before launch().
var damage_type: Damage.Type = Damage.Type.PIERCE
## Of the tower that shot it; 0 if none did (see Damage.level_factor()).
var tower_level := 0
## Whether its splash hurts flying enemies (see Tower.hits_fliers).
var hits_fliers := true
## Turns the model to point the way it flies (models face -Z, like Godot's
## forward). Off for round things where it doesn't matter.
@export var face_travel: bool = true
## How big it's drawn at each zoom. Its splash stays the same.
@export var zoom_scale: ZoomScale = preload("res://resources/zoom_scales/projectile.tres")
## Distance between neighbouring cell centres, in world units, to turn `speed`
## into world units per second. The tower sets it before launching.
var cell_length := 1.0
## World units around the landing point that take damage. 0 hits only the target.
var splash_radius := 0.0

## Damage per second it sets things on fire with (0 = not alight).
var _heat := 0.0
var _target: Enemy
var _aim := Vector3.ZERO


func _ready() -> void:
	if flame != null:
		flame.visible = false
	# It flies too briefly to follow the zoom.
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


## Catches fire if it is in someone's flames.
func _pass_flames() -> void:
	for node in get_tree().get_nodes_in_group(FLAMES):
		_heat = node.call(&"heat_at", global_position)
		if _heat > 0.0:
			if flame != null:
				flame.visible = true
			return


## Points the projectile along `motion` (see face_travel).
func _face(motion: Vector3) -> void:
	if face_travel and motion.length_squared() > 0.0000001 \
			and absf(motion.normalized().y) < 0.999:
		look_at(global_position + motion, Vector3.UP)


## Deals the damage at `point`, shows the impact and removes the projectile.
func _land(point: Vector3) -> void:
	if splash_radius > 0.0:
		var centre := Vector2(point.x, point.z)
		# A copy of the group, so enemies dying mid-loop do not upset it.
		for node in get_tree().get_nodes_in_group(Enemy.GROUP):
			var enemy := node as Enemy
			var there := Vector2(enemy.global_position.x, enemy.global_position.z)
			if enemy.is_alive() and (hits_fliers or not enemy.flying) \
					and centre.distance_to(there) <= splash_radius:
				enemy.take_damage(damage, damage_type, true, tower_level)
	elif _target_alive():
		if _heat > 0.0:
			_target.ignite(_heat, burn_seconds, true)
		_target.take_damage(damage, damage_type, true, tower_level)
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
