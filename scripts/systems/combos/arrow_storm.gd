class_name ArrowStorm
extends Node3D
## A cloud of arrows going up from several places and coming down over a round
## stretch of ground, under a growing shadow. The arrows stay stuck in the
## ground for a moment.

## Now everyone under it is hit, `hits` times in all.
signal hit(point: Vector3)

@export var arrows: MultiMeshInstance3D
## A disc of radius 1 that darkens the ground.
@export var shadow: MeshInstance3D
@export var count: int = 320
## Height of the arc, in cells.
@export var arc_cells: float = 4.5
## Size of an arrow, in cells (the mesh is one unit long, along Z).
@export var arrow_cells: float = 0.5
@export var stuck_seconds: float = 2.0

## Set before it enters the tree (global space).
var from: Array[Vector3] = []
var to := Vector3.ZERO
var cell_length := 1.0
var radius_cells := 1.0
var flight_seconds := 1.5
var rain_seconds := 1.0
var hits := 5

var _time := 0.0
var _hits_done := 0
var _starts: PackedVector3Array = []
var _ends: PackedVector3Array = []
var _delays: PackedFloat32Array = []
var _material: StandardMaterial3D


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	for i in count:
		_starts.append(from[i % from.size()] + Vector3(randfn(0.0, 0.04), 0.0, randfn(0.0, 0.04)) * cell_length)
		# Even over the disc.
		var out := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * radius_cells * cell_length
		_ends.append(to + Vector3(out.x, 0.0, out.y))
		_delays.append(rain_seconds * i / count)
	var mesh := arrows.multimesh.mesh
	arrows.multimesh = MultiMesh.new()
	arrows.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	arrows.multimesh.mesh = mesh
	arrows.multimesh.instance_count = count
	shadow.global_position = to + Vector3.UP * 0.04 * cell_length
	_material = shadow.get_active_material(0).duplicate() as StandardMaterial3D
	shadow.material_override = _material
	_fly()


func _physics_process(delta: float) -> void:
	_time += delta
	_fly()
	while _hits_done < hits and _time >= flight_seconds + rain_seconds * (_hits_done + 0.5) / hits:
		_hits_done += 1
		hit.emit(to)
	var over := _time - flight_seconds - rain_seconds
	shadow.scale = Vector3(1.0, 1.0, 1.0) * radius_cells * cell_length \
			* smoothstep(0.0, flight_seconds, _time)
	_material.albedo_color.a = 0.62 * smoothstep(0.0, flight_seconds, _time) * (1.0 - smoothstep(0.0, 0.5, over))
	arrows.transparency = smoothstep(stuck_seconds * 0.6, stuck_seconds, over)
	if over >= stuck_seconds:
		queue_free()


func _fly() -> void:
	var up := Vector3.UP * 4.0 * arc_cells * cell_length
	for i in count:
		var t := (_time - _delays[i]) / flight_seconds
		if t <= 0.0:
			arrows.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _starts[i]))
			continue
		t = minf(t, 1.0)
		var along := _ends[i] - _starts[i]
		var heading := (along + up * (1.0 - 2.0 * t)).normalized()
		var side := Vector3.RIGHT if absf(heading.y) > 0.999 else Vector3.UP
		arrows.multimesh.set_instance_transform(i, Transform3D(
				Basis.looking_at(heading, side).scaled(Vector3.ONE * arrow_cells * cell_length),
				_starts[i] + along * t + up * t * (1.0 - t)))
