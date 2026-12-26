class_name Citadel
extends ComboEffect
## A sniper ringed by six arrow towers. Walls rise between them and a keep
## lifts the sniper up: one fortress, for as long as it stands. All seven reach
## further, and fight as one: the sniper picks a target (by its own targeting
## order) and marks it, every arrow tower that can reach it goes for it, and it
## takes more damage from everything.

const CHANGES := &"citadel"
const LOOK_INTERVAL := 0.1

## Cells further every tower reaches.
@export var extra_reach: int = 2
## What the marked enemy takes, as a multiple of normal.
@export var exposure: float = 1.3

@export_group("Look")
## Copied for each side: one unit long along Z, one high and one thick, standing
## on y = 0, its middle at the origin.
@export var wall: Node3D
## Copied under each arrow tower. In cells, like the keep.
@export var bastion: Node3D
## In the middle, the sniper on top of it.
@export var keep: Node3D
## Paving between the walls, on level ground only. In cells.
@export var courtyard: Node3D
## Flags to wave: nodes with their cloth along +X.
@export var flags: Array[Node3D] = []
@export var puff_scene: PackedScene
## Sizes in cells.
@export var wall_height: float = 0.24
@export var wall_thickness: float = 0.1
@export var keep_height: float = 0.45
## Seconds all of it takes to rise.
@export var rise_seconds: float = 2.4
@export var laser_color: Color = Color(1.0, 0.25, 0.15)

## Who the fortress is shooting at, or null.
var target: Enemy

var _sniper: Tower
## The arrow towers, in order round the sniper.
var _ring: Array[Tower] = []
var _length := 1.0
var _sniper_stood := Vector3.ZERO
var _look_in := 0.0
var _laser: Beam
var _rising: Tween


func _ready() -> void:
	_sniper = formation.core
	_length = _sniper.cell_length
	for direction in HexGrid.DIRECTIONS:
		for tower in formation.feeders:
			if tower.cell == _sniper.cell + direction:
				_ring.append(tower)
	var further := StatChange.new()
	further.property = &"extra_reach"
	further.op = StatChange.Op.ADD
	further.amount = extra_reach
	for tower in formation.members():
		tower.set_outside_changes(CHANGES, [further] as Array[StatChange])
	_laser = Beam.new()
	add_child(_laser)
	_sniper_stood = _sniper.position
	_build()


func _physics_process(delta: float) -> void:
	for i in flags.size():
		flags[i].rotation.y = 0.35 * sin(Time.get_ticks_msec() * 0.003 + i * 1.3)
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_INTERVAL
	if not _can_reach(target):
		_choose()
	if target != null:
		target.mark(LOOK_INTERVAL * 4.0)
		target.expose(exposure, LOOK_INTERVAL * 4.0)


## Whether any of its towers can hit `enemy`.
func _can_reach(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and enemy.is_alive() and formation.members().any(
			func(tower: Tower) -> bool: return tower.target_cells().has(enemy.cell))


## Picks the next target for all of them: the sniper's choice of everyone any
## of them can hit.
func _choose() -> void:
	target = null
	for tower in formation.members():
		for enemy in tower.enemies_in_range():
			if target == null or TargetOrder.comes_first(_sniper.target_order, enemy, target,
					_sniper.global_position):
				target = enemy
	for tower in formation.members():
		tower.focus = target
	if target != null:
		_laser.flash(_sniper.muzzle_position(), target.aim_point(), laser_color, 0.03 * _length, 0.35)
		triggered.emit()


## Raises the fortress: bastions first, then the walls between them, then the
## keep with the sniper on it.
func _build() -> void:
	_rising = create_tween().set_parallel()
	var step := rise_seconds / 4.0
	for i in _ring.size():
		var here := _ring[i].global_position
		var foot := bastion.duplicate() as Node3D
		add_child(foot)
		foot.scale = Vector3.ONE * _length
		_raise(foot, here, 0.5, step * i / _ring.size(), step)
		var next := _ring[(i + 1) % _ring.size()].global_position
		var side := wall.duplicate() as Node3D
		add_child(side)
		# Slanted along the ground, but always upright.
		var along := next - here
		side.global_basis = Basis(along.cross(Vector3.UP).normalized() * wall_thickness * _length,
				Vector3.UP * wall_height * _length, along)
		_raise(side, (here + next) * 0.5, wall_height * 1.5, step * (1.0 + 0.8 * i / _ring.size()), step)
	bastion.visible = false
	wall.visible = false
	keep.scale = Vector3.ONE * _length
	_raise(keep, _sniper.global_position, keep_height * 1.6, step * 2.0, step * 2.0)
	_rising.tween_method(_lift_sniper, 0.0, 1.0, step * 2.0).set_delay(step * 2.0) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	courtyard.visible = _is_level()
	courtyard.scale = Vector3.ONE * _length
	courtyard.global_position = _sniper.global_position


## Brings `piece` up out of the ground to `at`, from `depth` cells down.
func _raise(piece: Node3D, at: Vector3, depth: float, delay: float, seconds: float) -> void:
	piece.global_position = at + Vector3.DOWN * depth * _length
	_rising.tween_property(piece, "global_position", at, seconds).set_delay(delay) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_rising.tween_callback(_puff.bind(at)).set_delay(delay)


func _lift_sniper(share: float) -> void:
	if is_instance_valid(_sniper):
		_sniper.position = _sniper_stood + Vector3.UP * share * keep_height * _length


func _puff(at: Vector3) -> void:
	if puff_scene == null:
		return
	var puff := puff_scene.instantiate() as Node3D
	if "radius" in puff:
		puff.radius = 0.3 * _length
	add_child(puff)
	puff.global_position = at


func _is_level() -> bool:
	var grid := _sniper.grid
	return _ring.all(func(tower: Tower) -> bool:
		return grid.get_height(tower.cell) == grid.get_height(_sniper.cell))


## The whole courtyard, and where the walls run.
func cleared_ground() -> Dictionary:
	var grid := _sniper.grid
	var middle := _flat(grid, _sniper.cell)
	var cleared := {_sniper.cell: [[PackedVector2Array([middle]), grid.hex_size]]}
	for i in _ring.size():
		var here := _flat(grid, _ring[i].cell)
		var walls: PackedVector2Array = [_flat(grid, _ring[i - 1].cell), here,
				_flat(grid, _ring[(i + 1) % _ring.size()].cell)]
		cleared[_ring[i].cell] = [[walls, 0.4 * grid.hex_size],
				[PackedVector2Array([middle, here]), 0.6 * grid.hex_size]]
	return cleared


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var spot := grid.axial_to_world(hex)
	return Vector2(spot.x, spot.z)


func _stop() -> void:
	set_physics_process(false)
	if _rising != null:
		_rising.kill()
	for tower in formation.members():
		if is_instance_valid(tower):
			tower.focus = null
			tower.set_outside_changes(CHANGES, [] as Array[StatChange])
	if is_instance_valid(_sniper):
		_sniper.position = _sniper_stood
	visible = false
