class_name CoilWorks
extends RewardEffect
## Lightning towers near each other keep an arc running between them, and it
## shocks every enemy that goes through it.

## The most hexes between two towers it joins, and arcs a tower can have.
@export_range(1, 8) var reach: int = 3
@export_range(1, 6) var arcs_per_tower: int = 2
## What going through does, in seconds' worth of both towers' damage.
@export var shock_seconds: float = 1.0
## How near the arc counts as in it, in cells.
@export_range(0.05, 1.0, 0.05) var touch_cells: float = 0.3
## Seconds before the same arc can shock the same enemy again.
@export var rest_seconds: float = 3.0

@export_group("Look")
@export var arc_color := Color(0.6, 0.88, 1.0, 0.9)
## In cells.
@export var arc_width: float = 0.03

## Seconds between two looks at who is in an arc. The fastest enemies move much
## less than touch_cells meanwhile.
const CHECK_SECONDS := 0.05
const FLICKER := 0.06

## Pairs of towers with an arc between them.
var arcs: Array[Array] = []

var _mesh: MeshInstance3D
var _shape := RandomNumberGenerator.new()
var _check_in := 0.0
var _flicker_in := 0.0
## [arc's towers' ids, enemy's id] -> seconds until it can be shocked again.
var _resting: Dictionary[Vector3i, float] = {}


func _ready() -> void:
	_mesh = LightningMesh.make_node(arc_color)
	add_child(_mesh)
	system.tower_builder.tower_built.connect(_find_arcs.unbind(1))
	system.tower_builder.tower_sold.connect(_find_arcs.unbind(1))
	_find_arcs()


## Joins the nearest pairs first.
func _find_arcs() -> void:
	var towers: Array[Tower] = []
	for tower: Tower in system.tower_builder.towers.values():
		if tower is ChainTower:
			towers.append(tower)
	var pairs: Array[Array] = []
	for i in towers.size():
		for k in range(i + 1, towers.size()):
			if HexGrid.distance(towers[i].cell, towers[k].cell) <= reach:
				pairs.append([towers[i], towers[k]])
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		return HexGrid.distance(a[0].cell, a[1].cell) < HexGrid.distance(b[0].cell, b[1].cell))
	var count: Dictionary[Tower, int] = {}
	arcs.clear()
	for pair in pairs:
		if count.get(pair[0], 0) < arcs_per_tower and count.get(pair[1], 0) < arcs_per_tower:
			arcs.append(pair)
			for tower: Tower in pair:
				count[tower] = count.get(tower, 0) + 1


func _physics_process(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in += CHECK_SECONDS
	for key: Vector3i in _resting.keys():
		_resting[key] -= CHECK_SECONDS
		if _resting[key] <= 0.0:
			_resting.erase(key)
	if arcs.is_empty():
		return
	var there := enemies()
	for arc in arcs:
		var a: Tower = arc[0]
		var b: Tower = arc[1]
		var from := Vector2(a.global_position.x, a.global_position.z)
		var to := Vector2(b.global_position.x, b.global_position.z)
		var near := touch_cells * a.cell_length
		for enemy in there:
			var at := Vector2(enemy.global_position.x, enemy.global_position.z)
			if not enemy.is_alive() or at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) > near:
				continue
			var key := Vector3i(hash(a.cell), hash(b.cell), enemy.get_instance_id() % 2147483647)
			if not _resting.has(key):
				_resting[key] = rest_seconds
				enemy.take_damage((a.damage / a.fire_interval + b.damage / b.fire_interval) * shock_seconds,
						Damage.Type.SHOCK)


func _process(delta: float) -> void:
	_flicker_in -= delta
	if _flicker_in > 0.0:
		return
	_flicker_in = FLICKER
	var paths: Array = []
	for arc in arcs:
		paths.append([arc[0].muzzle_position(), arc[1].muzzle_position()] as Array[Vector3])
	_mesh.mesh = null if paths.is_empty() else LightningMesh.build(paths, arc_width * HexGrid.SQRT3 * system.tower_builder.map.grid.hex_size,
			get_viewport().get_camera_3d(), _shape, 5, 0.04)
	_mesh.global_transform = Transform3D.IDENTITY
