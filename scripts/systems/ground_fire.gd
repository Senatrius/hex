class_name GroundFire
extends Node3D
## A patch of burning ground left where a shot lands (see LandingEffectMod).
## Every enemy standing in it takes damage over time until it burns out. Its
## look lives in ground_fire.tscn: a flat, unit-radius mesh that flickers and
## fades.

## Seconds it burns.
@export var duration: float = 4.0
@export var damage_per_second: float = 3.0
## Radius it burns, in cells.
@export var radius_cells: float = 0.6
## It burns only enemies about level with it, within this much of a cell above
## or below: a fire on the ground doesn't reach a bridge deck over it.
@export var reach_up_cells: float = 0.15
## The flat shape scaled to the radius. Its material is duplicated per fire.
@export var flame: MeshInstance3D

## Distance between neighbouring cell centres, in world units. Set by whoever
## spawns it, before it enters the tree.
var cell_length := 1.0

var _age := 0.0
var _material: StandardMaterial3D
var _base_alpha := 1.0


func _ready() -> void:
	if flame != null:
		flame.scale = Vector3(radius_cells * cell_length, 1.0, radius_cells * cell_length)
		_material = flame.material_override.duplicate() as StandardMaterial3D
		flame.material_override = _material
		_base_alpha = _material.albedo_color.a


## Starts its time again, as if just lit.
func rekindle() -> void:
	_age = 0.0


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	_burn(damage_per_second * delta)
	if _material != null:
		# Flickers, and fades over the last third.
		var fade := clampf((duration - _age) / (duration / 3.0), 0.0, 1.0)
		var flicker := 0.8 + 0.2 * sin(_age * 23.0) * sin(_age * 7.0)
		_material.albedo_color.a = _base_alpha * fade * flicker


func _burn(amount: float) -> void:
	var radius := radius_cells * cell_length
	var centre := Vector2(global_position.x, global_position.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying:
			continue
		var there := Vector2(enemy.global_position.x, enemy.global_position.z)
		if centre.distance_to(there) <= radius \
				and absf(enemy.global_position.y - global_position.y) <= reach_up_cells * cell_length:
			enemy.take_damage(amount, Damage.Type.FIRE, false)
