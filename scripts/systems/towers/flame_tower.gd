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

## Arrows that fly through the flames set things on fire with this share of
## the flame's damage per second (see Projectile.catches_fire).
@export_range(0.0, 1.0, 0.05) var arrow_heat: float = 0.4

@export_group("Upgrades")
## Seconds enemies keep burning after the flame touches them (0 = they
## don't), at afterburn_share of the flame's damage per second.
@export var afterburn_seconds: float = 0.0
@export_range(0.0, 1.0, 0.05) var afterburn_share: float = 0.25
## Whether that fire spreads to other enemies on the same cell.
@export var afterburn_spreads: bool = false
## Seconds road cells it fires on keep burning (0 = they don't).
@export var scorch_seconds: float = 0.0
## Damage per second of the scorched road.
@export var scorch_dps: float = 2.0
## Speed of enemies in the flames, as a share of normal (1 = no slow).
@export_range(0.1, 1.0, 0.05) var smoke_slow: float = 1.0
## The burning road (made when scorching first).
@export var fire_scene: PackedScene = preload("res://scenes/ground_fire.tscn")
@export_group("")

var _flame_left := 0.0
## Seconds each enemy in its flames has been there, by instance id (see
## FlameMod).
var _heated: Dictionary[int, float] = {}
var _scorch: CellFires


func _init() -> void:
	# Its kind of damage, unless its scene says otherwise.
	damage_type = Damage.Type.FIRE


## It doesn't pick targets.
func chooses_targets() -> bool:
	return false


func _ready() -> void:
	super()
	if flame != null:
		flame.emitting = false
		_size_flame()


func _targets_changed() -> void:
	if is_inside_tree():
		_size_flame()


## Makes the flame reach the end of its pattern.
func _size_flame() -> void:
	if flame != null:
		var reached := reach_pattern()
		var reach := reached.reach if reached != null else 2
		# Particles fly the pattern's length in their lifetime (the tower may be
		# scaled, so do it in the flame's own space).
		var scale_factor := flame.global_basis.get_scale().z
		flame.initial_velocity_min = reach * cell_length / flame.lifetime / maxf(scale_factor, 0.001)
		flame.initial_velocity_max = flame.initial_velocity_min * 1.15
		flame.scale_amount_min = puff_cells * cell_length / maxf(scale_factor, 0.001)
		flame.scale_amount_max = flame.scale_amount_min * 1.6


func _physics_process(delta: float) -> void:
	super(delta)
	_flame_left = maxf(_flame_left - delta, 0.0)
	var burning := _flame_left > 0.0 and not dormant
	if burning != is_in_group(Projectile.FLAMES):
		if burning:
			add_to_group(Projectile.FLAMES)
		else:
			remove_from_group(Projectile.FLAMES)
	if flame != null:
		flame.emitting = burning


## How hot its flames set things alight at `point` (see Projectile.FLAMES).
func heat_at(point: Vector3) -> float:
	if grid == null or not _targets.has(grid.world_to_axial(map_transform.affine_inverse() * point)):
		return 0.0
	return damage / maxf(fire_interval, 0.01) * arrow_heat


func _attack() -> bool:
	var targets := find_targets(1 << 16)
	_heat_up(targets)
	if targets.is_empty():
		return false
	var afterburn_dps := damage / maxf(fire_interval, 0.01) * afterburn_share
	for enemy in targets:
		if afterburn_seconds > 0.0:
			enemy.ignite(afterburn_dps * enemy.level_factor(tally), afterburn_seconds,
					afterburn_spreads, tally)
		if smoke_slow < 1.0:
			enemy.slow(smoke_slow, fire_interval + 0.1)
		# Many weak hits: armour all but stops it. The fire it leaves burns on.
		enemy.take_damage(damage * _heat_factor(enemy), damage_type, true, tally)
	if scorch_seconds > 0.0:
		_scorch_road()
	_flame_left = flame_linger
	return true


## Counts how long everyone has been in its flames; whoever got out has cooled
## down.
func _heat_up(targets: Array[Enemy]) -> void:
	var heated: Dictionary[int, float] = {}
	for enemy in targets:
		var id := enemy.get_instance_id()
		heated[id] = _heated.get(id, 0.0) + fire_interval
	_heated = heated


## What the flames' damage to `enemy` is multiplied by for the time it has been
## in them.
func _heat_factor(enemy: Enemy) -> float:
	var factor := 1.0
	for mod in mods:
		var bellows := mod as FlameMod
		if bellows != null:
			factor = maxf(factor, minf(1.0 + bellows.heat_per_second
					* _heated.get(enemy.get_instance_id(), 0.0), bellows.most_heat))
	return factor


## Damage per second it does to whoever stays in its flames.
func flame_dps() -> float:
	return damage / maxf(fire_interval, 0.01)


## Sets the road cells in its flames alight (or keeps them burning).
func _scorch_road() -> void:
	if road == null:
		return
	if _scorch == null:
		_scorch = CellFires.new(self, fire_scene)
	for hex in target_cells():
		if road.has_cell(hex):
			# On the ground road, or on the deck if that's all the road there is.
			_scorch.light(hex, road_cell_position(road.get_cell(hex)), cell_length,
					scorch_seconds, scorch_dps)
