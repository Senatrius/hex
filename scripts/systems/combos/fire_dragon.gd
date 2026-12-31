class_name FireDragon
extends Node3D

signal passed(point: Vector3)

## Cells per second.
@export var speed: float = 4.5
## How near an enemy must be to be burnt, in cells. Up and down don't matter:
## it takes fliers too.
@export var radius_cells: float = 0.45
@export var head: Node3D
## Copied for the body, each smaller than the one before.
@export var segment: Node3D
## Trails from its head. Its puffs are sized in cells (puff_cells).
@export var fire: CPUParticles3D
@export var puff_cells: float = 0.22
@export_range(0, 40) var segments: int = 14
## Gap between them, height it flies at and how much it weaves, in cells.
@export var segment_gap: float = 0.13
@export var height_cells: float = 0.4
@export var weave_cells: float = 0.12
## Size, in cells (the head is about one unit long).
@export var size_cells: float = 0.6

var route: Curve3D
var map_transform := Transform3D.IDENTITY
var cell_length := 1.0
var damage := 0.0
var burn_dps := 0.0
var burn_seconds := 4.0
var source: TowerTally

var _flown := 0.0
var _body: Array[Node3D] = []
var _hit: Dictionary[int, bool] = {}


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	for i in segments:
		var part := segment.duplicate() as Node3D
		add_child(part)
		_body.append(part)
	segment.visible = false
	fire.scale_amount_min = puff_cells * cell_length * 0.6
	fire.scale_amount_max = puff_cells * cell_length * 1.4
	_place()


func _physics_process(delta: float) -> void:
	_flown += speed * cell_length * delta
	var length := route.get_baked_length()
	if _flown - segments * segment_gap * cell_length > length:
		queue_free()
		return
	_place()
	fire.emitting = _flown <= length
	if _flown <= length:
		_burn()
		passed.emit(map_transform * route.sample_baked(_flown))


func _place() -> void:
	_put(head, _flown, 1.0)
	for i in _body.size():
		_put(_body[i], _flown - (i + 1) * segment_gap * cell_length, 1.0 - 0.75 * i / _body.size())


func _put(part: Node3D, at: float, size: float) -> void:
	part.visible = at >= 0.0 and at <= route.get_baked_length()
	if not part.visible:
		return
	var here := _point(at)
	var ahead := _point(at + 0.05 * cell_length)
	part.global_position = here
	if here.distance_squared_to(ahead) > 0.0001:
		part.look_at(ahead)
	part.scale = Vector3.ONE * size_cells * cell_length * size


func _point(at: float) -> Vector3:
	var weave := sin(at / cell_length * 5.0) * weave_cells
	return map_transform * route.sample_baked(clampf(at, 0.0, route.get_baked_length())) \
			+ Vector3.UP * (height_cells + weave) * cell_length


func _burn() -> void:
	for enemy in Enemy.near(head.global_position, radius_cells * cell_length):
		if not _hit.has(enemy.get_instance_id()):
			_hit[enemy.get_instance_id()] = true
			enemy.ignite(burn_dps, burn_seconds, true, source)
			enemy.take_damage(damage, Damage.Type.FIRE, false, source)
