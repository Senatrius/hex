class_name FlameTower
extends Tower
## A flamethrower: no projectiles, it burns every enemy in its target cells (a
## short cone the way it faces) a little at a time, `damage` each attack.
## Strong against groups, so angling it down a stretch of road matters. The
## flame keeps going while it has something to burn.

## Flames shown while it burns. Optional. Its emission points along -Z; its
## speed is set so the flames reach the end of the pattern.
@export var flame: CPUParticles3D
## Seconds the flame keeps going after the last attack.
@export var flame_linger: float = 0.3
## Size of a flame puff, in cells (the particle mesh should be 1 unit across).
@export var puff_cells: float = 0.2

var _flame_left := 0.0


func _ready() -> void:
	super()
	if flame != null:
		flame.emitting = false
		var reach := pattern.reach if pattern != null else 2
		# Particles fly the pattern's length in their lifetime (the tower may be
		# scaled, so do it in the flame's own space).
		var scale_factor := flame.global_basis.get_scale().z
		flame.initial_velocity_min = reach * cell_length / flame.lifetime / maxf(scale_factor, 0.001)
		flame.initial_velocity_max = flame.initial_velocity_min * 1.15
		flame.scale_amount_min = puff_cells * cell_length / maxf(scale_factor, 0.001)
		flame.scale_amount_max = flame.scale_amount_min * 1.6


func _process(delta: float) -> void:
	super(delta)
	if flame != null:
		_flame_left = maxf(_flame_left - delta, 0.0)
		flame.emitting = _flame_left > 0.0 and not dormant


func _attack() -> bool:
	var targets := find_targets(1 << 16)
	if targets.is_empty():
		return false
	for enemy in targets:
		enemy.take_damage(damage)
	_flame_left = flame_linger
	return true
