class_name PowderKeg
extends Node3D
## A stack of powder that blows up when a cannon's shell lands close to it, and
## is stacked up again after a while. Whatever carries it adds it as a child.

const GROUP := &"powder_kegs"

## How near a shell must land, and how far the blast reaches, in cells.
@export var set_off_cells: float = 1.0
@export var blast_cells: float = 1.6
## The blast, as a multiple of what the shell did.
@export var strength: float = 3.0
## Seconds until it is back.
@export var refill_seconds: float = 10.0
@export var blast_scene: PackedScene = preload("res://scenes/impact.tscn")

## World units per cell. Set by whatever carries it.
var cell_length := 1.0

var _left := 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			visible = true


func is_ready() -> bool:
	return _left <= 0.0


func refill() -> void:
	_left = 0.0
	visible = true


## A shell of `source` that did `power` landed at `point`.
func set_off(point: Vector3, power: float, source: TowerTally) -> void:
	if not is_ready() or _flat(point - global_position) > set_off_cells * cell_length:
		return
	_left = refill_seconds
	visible = false
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.flying \
				and _flat(enemy.global_position - global_position) <= blast_cells * cell_length:
			enemy.take_damage(power * strength, Damage.Type.CRUSH, true, source)
	var blast := blast_scene.instantiate() as Impact
	blast.radius = blast_cells * cell_length
	# Beside whatever carries it, which may be scaled.
	get_parent().get_parent().add_child(blast)
	blast.global_position = global_position


static func _flat(gap: Vector3) -> float:
	return Vector2(gap.x, gap.z).length()
