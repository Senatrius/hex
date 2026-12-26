class_name GreatBoulder
extends Node3D
## The great bombard's boulder in the air: a high arc to where it lands, with a
## ring closing in on the spot, then a burst and a crater that fades.

signal landed(point: Vector3)

@export var ball: Node3D
## Lies on the ground where it will land, shrinking to the boulder's size.
@export var ring: Node3D
@export var burst_scene: PackedScene
@export var crater: MeshInstance3D
## Height of the arc, in cells.
@export var arc_cells: float = 4.0
@export var crater_seconds: float = 6.0

## Set before it enters the tree (global space).
var from := Vector3.ZERO
var to := Vector3.ZERO
var cell_length := 1.0
var radius_cells := 0.4
var blast_cells := 1.0
var flight_seconds := 1.7

var _time := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	ball.scale *= radius_cells * cell_length
	ball.global_position = from
	ring.global_position = to + Vector3.UP * 0.05 * cell_length
	crater.visible = false
	crater.global_position = to + Vector3.UP * 0.03 * cell_length
	crater.scale = Vector3(1.0, 0.1, 1.0) * blast_cells * cell_length * 0.8


func _physics_process(delta: float) -> void:
	_time += delta
	var t := minf(_time / flight_seconds, 1.0)
	ball.global_position = from.lerp(to, t) + Vector3.UP * 4.0 * arc_cells * cell_length * t * (1.0 - t)
	ball.rotate_x(delta * 6.0)
	ring.scale = Vector3.ONE * lerpf(blast_cells * 1.6, blast_cells, t) * cell_length
	if t >= 1.0:
		_land()


func _land() -> void:
	set_physics_process(false)
	ball.visible = false
	ring.visible = false
	crater.visible = true
	if burst_scene != null:
		var burst := burst_scene.instantiate() as Node3D
		if "radius" in burst:
			burst.radius = blast_cells * cell_length
		add_child(burst)
		burst.global_position = to
	landed.emit(to)
	var tween := create_tween()
	tween.tween_interval(crater_seconds * 0.6)
	tween.tween_property(crater, "transparency", 1.0, crater_seconds * 0.4)
	tween.tween_callback(queue_free)
