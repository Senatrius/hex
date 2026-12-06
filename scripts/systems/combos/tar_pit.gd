class_name TarPit
extends ComboEffect
## Mud pit + flamethrower: the mud is flammable. Every mud cell inside the
## flame's cone catches fire and keeps burning for `burn_seconds` after the
## flame last touched it, hurting whatever stands there (still slowed by the
## mud). The flamethrower has to be turned towards the mud.

@export var burn_seconds: float = 3.0
@export var damage_per_second: float = 4.0
## The burning ground (a GroundFire scene), one per burning cell.
@export var fire_scene: PackedScene

var _mud: MudTower
var _flame: FlameTower
## Burning mud cell → its fire.
var _fires: Dictionary[Vector2i, GroundFire] = {}


func _ready() -> void:
	_mud = formation.member(MudTower) as MudTower
	_flame = formation.member(FlameTower) as FlameTower
	_flame.fired.connect(_on_flame)


func _stop() -> void:
	if is_instance_valid(_flame) and _flame.fired.is_connected(_on_flame):
		_flame.fired.disconnect(_on_flame)
	for fire in _fires.values():
		if is_instance_valid(fire):
			# Out now, not at the end of the frame.
			fire.set_process(false)
			fire.queue_free()
	_fires.clear()


## The mud cells the flame reaches.
func burning_reach() -> Array[Vector2i]:
	var mud_cells: Dictionary[Vector2i, bool] = {}
	for hex in _mud.target_cells():
		mud_cells[hex] = true
	var reach: Array[Vector2i] = []
	for hex in _flame.target_cells():
		if mud_cells.has(hex) and _mud.grid.has_hex(hex) and _mud.grid.get_height(hex) > 0:
			reach.append(hex)
	return reach


func _on_flame() -> void:
	var lit := false
	for hex in burning_reach():
		var fire: GroundFire = _fires.get(hex)
		if fire != null and is_instance_valid(fire) and not fire.is_queued_for_deletion():
			# Still burning: keep it going.
			fire.rekindle()
			continue
		fire = fire_scene.instantiate() as GroundFire
		fire.cell_length = _mud.cell_length
		fire.duration = burn_seconds
		fire.damage_per_second = damage_per_second
		add_child(fire)
		# Just above the mud patch, so the burning cell glows.
		var up := _mud.map_transform.basis.y.normalized()
		fire.global_position = _mud.cell_position(hex, true) + up * 0.08 * _mud.grid.hex_size
		_fires[hex] = fire
		lit = true
	if lit:
		triggered.emit()
