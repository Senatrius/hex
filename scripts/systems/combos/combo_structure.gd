class_name ComboStructure
extends Node3D
## What a formation is built into: something under each of its towers, walls
## between those next to each other, and pieces of its own. It rises out of the
## ground when the player forms it.
##
## Its pieces are children of this node, all optional, standing on y = 0. Sizes
## are in cells (from the middle of one hex to the next), but for those that
## are stretched: `wall` and `kerb` are one unit long along Z.

## Copied under every tower but the core, looking (-Z) the way the tower does.
@export var foot: Node3D
## Under the core instead.
@export var core_foot: Node3D
## Copied between every two towers `link_cells` apart, its middle at the origin.
@export var wall: Node3D
## Copied along the road the recipe needs, between every two of its hexes, the
## road running along Z.
@export var kerb: Node3D
## In the middle of all the towers.
@export var middle: Node3D
## Whether `middle` is only for level ground (paving, say).
@export var middle_needs_level: bool = false
## How far apart the towers are that a wall joins.
@export_range(1, 3) var link_cells: int = 1
## Whether walls run to the core too, not only round it.
@export var core_linked: bool = true
## How far the core stands up on its foot.
@export var core_lift: float = 0.0
## Trees keep this far from it, in hex sizes.
@export var clear_width: float = 0.45
@export_group("Rising")
@export var rise_seconds: float = 1.8
## How deep pieces start.
@export var depth: float = 0.6
@export var puff_scene: PackedScene
@export_group("Flags")
## Nodes with their cloth along +X, to wave.
@export var flags: Array[Node3D] = []

var _formation: Formation
var _length := 1.0
var _core_stood := Vector3.ZERO
var _rising: Tween


func _process(_delta: float) -> void:
	for i in flags.size():
		flags[i].rotation.y = 0.35 * sin(Time.get_ticks_msec() * 0.003 + i * 1.3)


## Builds it round `formation`: rising piece by piece, or standing at once (in a
## game that is loaded).
func build(formation: Formation, at_once: bool) -> void:
	_formation = formation
	var core := formation.core
	_length = core.cell_length
	_core_stood = core.position
	if not at_once:
		_rising = create_tween().set_parallel()
	var step := rise_seconds / 3.0
	for tower in formation.feeders:
		_put_copy(foot, _standing(tower), step * randf())
	for joint in formation.joints:
		_put_copy(kerb, _between(_road_point(joint[0]), _road_point(joint[1])), step * randf())
	for pair in _links():
		_put_copy(wall, _between(pair[0].global_position, pair[1].global_position), step * (1.0 + 0.6 * randf()))
	for template: Node3D in [foot, wall, kerb]:
		if template != null:
			template.visible = false
	if core_foot != null:
		_put(core_foot, _standing(core), step)
	if middle != null:
		middle.visible = not middle_needs_level or _is_level()
		_put(middle, Transform3D(Basis.from_scale(Vector3.ONE * _length), formation.middle()), step)
	if at_once:
		_lift_core(1.0)
	elif core_lift > 0.0:
		_rising.tween_method(_lift_core, 0.0, 1.0, step).set_delay(step) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Puts the core back on the ground.
func take_down() -> void:
	if _rising != null:
		_rising.kill()
	visible = false
	if _formation != null and is_instance_valid(_formation.core):
		_formation.core.position = _core_stood


## Where trees would be in the way (see ComboEffect.cleared_ground()).
func cleared_ground() -> Dictionary:
	var grid := _formation.core.grid
	var cleared := {}
	var width := clear_width * grid.hex_size
	var centre := Vector2.ZERO
	for tower in _formation.members():
		centre += _flat(grid, tower.cell) / _formation.members().size()
	for tower in _formation.members():
		var here := _flat(grid, tower.cell)
		cleared[tower.cell] = [[PackedVector2Array([here, here if middle == null else centre]), width]]
	if link_cells == 1 and wall != null:
		for pair in _links():
			var line := PackedVector2Array([_flat(grid, pair[0].cell), _flat(grid, pair[1].cell)])
			for tower in pair:
				cleared[tower.cell].append([line, width])
	if kerb != null:
		for joint in _formation.joints:
			var line := PackedVector2Array([_flat(grid, joint[0]), _flat(grid, joint[1])])
			for hex: Vector2i in joint:
				cleared.get_or_add(hex, []).append([line, width])
	return cleared


## The pairs of towers a wall runs between.
func _links() -> Array[Array]:
	var towers := _formation.members() if core_linked else _formation.feeders
	var pairs: Array[Array] = []
	for i in towers.size():
		for k in range(i + 1, towers.size()):
			if HexGrid.distance(towers[i].cell, towers[k].cell) == link_cells:
				pairs.append([towers[i], towers[k]])
	return pairs


func _put_copy(template: Node3D, at: Transform3D, delay: float) -> void:
	if template == null:
		return
	var copy := template.duplicate() as Node3D
	add_child(copy)
	_put(copy, at, delay)


## Brings `piece` up out of the ground to `at`.
func _put(piece: Node3D, at: Transform3D, delay: float) -> void:
	piece.global_transform = at
	if _rising == null:
		return
	piece.global_position = at.origin + Vector3.DOWN * depth * _length
	_rising.tween_property(piece, "global_position", at.origin, rise_seconds / 3.0).set_delay(delay) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_rising.tween_callback(_puff.bind(at.origin)).set_delay(delay)


func _puff(at: Vector3) -> void:
	if puff_scene == null:
		return
	var puff := puff_scene.instantiate() as Node3D
	if "radius" in puff:
		puff.radius = 0.3 * _length
	add_child(puff)
	puff.global_position = at


func _lift_core(share: float) -> void:
	if is_instance_valid(_formation.core):
		_formation.core.position = _core_stood + Vector3.UP * share * core_lift * _length


## On the ground under `tower`, looking the way it does.
func _standing(tower: Tower) -> Transform3D:
	var ahead := tower.grid.axial_to_world(tower.cell + HexGrid.DIRECTIONS[tower.facing]) \
			- tower.grid.axial_to_world(tower.cell)
	ahead = tower.map_transform.basis * Vector3(ahead.x, 0.0, ahead.z)
	return Transform3D(Basis.looking_at(ahead).scaled(Vector3.ONE * _length), tower.global_position)


## From `a` to `b`: along the slope, but always upright.
func _between(a: Vector3, b: Vector3) -> Transform3D:
	var along := b - a
	return Transform3D(Basis(Vector3.UP.cross(along).normalized() * _length, Vector3.UP * _length, along),
			(a + b) * 0.5)


func _road_point(hex: Vector2i) -> Vector3:
	return _formation.core.road_cell_position(_formation.core.road.get_cell(hex))


func _is_level() -> bool:
	var core := _formation.core
	return _formation.feeders.all(func(tower: Tower) -> bool:
		return core.grid.get_height(tower.cell) == core.grid.get_height(core.cell))


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var spot := grid.axial_to_world(hex)
	return Vector2(spot.x, spot.z)
