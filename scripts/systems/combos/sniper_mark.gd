class_name SniperMark
extends ComboEffect
## Sniper + arrow tower: every `mark_interval` seconds the sniper marks an
## enemy in its reach with a red laser (see Enemy.mark()), picking one that is
## in the arrow tower's cells or about to walk into them. The arrow tower shoots
## marked enemies first and harder (its `mod`). Both towers keep shooting as
## before; marking doesn't use up the sniper's shot.

## The mod given to the arrow tower while the combo stands.
@export var mod: MarkedTargetMod
@export var mark_interval: float = 4.0
@export var mark_seconds: float = 5.0
## How many cells ahead an enemy may be from the arrow tower's cells and still
## count as heading into them.
@export var look_ahead_cells: int = 3

@export_group("Laser")
@export var laser_color: Color = Color(1.0, 0.15, 0.1, 0.9)
@export var laser_time: float = 0.35
## Laser width, as a share of a cell.
@export var laser_width: float = 0.015

var _sniper: SniperTower
var _arrows: Tower
var _wait := 0.0
var _laser: Beam


func _ready() -> void:
	_sniper = formation.member(SniperTower) as SniperTower
	for tower in formation.members():
		if tower != _sniper:
			_arrows = tower
			break
	_arrows.add_mod(mod)
	_laser = Beam.new()
	_laser.name = "Laser"
	add_child(_laser)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var enemy := pick_target()
	if enemy == null:
		# Nothing to mark: look again shortly rather than every frame.
		_wait = 0.1
		return
	enemy.mark(mark_seconds)
	_sniper.aim_at(enemy)
	_laser.flash(_sniper.global_transform * (Vector3.UP * _sniper.muzzle_height),
			enemy.aim_point(), laser_color, laser_width * _sniper.cell_length, laser_time)
	_wait = mark_interval
	triggered.emit()


## The enemy the sniper would mark now, or null: unmarked enemies in its reach,
## those already in the arrow tower's cells first, then those heading into
## them, then the rest; ties go to the one furthest along.
func pick_target() -> Enemy:
	var arrow_cells: Dictionary[Vector2i, bool] = {}
	for hex in _arrows.target_cells():
		arrow_cells[hex] = true
	var best: Enemy = null
	var best_rank := 3
	for enemy in _sniper.enemies_in_range():
		if enemy.is_marked():
			continue
		var rank := _rank(enemy, arrow_cells)
		if best == null or rank < best_rank \
				or (rank == best_rank and enemy.remaining_distance() < best.remaining_distance()):
			best = enemy
			best_rank = rank
	return best


func _rank(enemy: Enemy, arrow_cells: Dictionary[Vector2i, bool]) -> int:
	if arrow_cells.has(enemy.cell):
		return 0
	for step in range(1, look_ahead_cells + 1):
		if arrow_cells.has(enemy.cell_ahead(step)):
			return 1
	return 2


func _stop() -> void:
	set_process(false)
	if is_instance_valid(_arrows):
		_arrows.remove_mod(mod)
