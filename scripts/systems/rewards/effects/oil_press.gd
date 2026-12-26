class_name OilPress
extends RewardEffect
## Enemies that die on fire (burning, or killed by fire) blow up a moment
## later: enemies close by take a share of the dead one's full health as fire
## damage and catch fire, so one blast can set off the next.

## The blast's damage, as a share of the dead enemy's full health.
@export_range(0.0, 2.0, 0.05) var health_share: float = 0.25
@export var radius_cells: float = 0.8
## The fire it leaves on those it hits.
@export var burn_dps: float = 2.0
@export var burn_seconds: float = 2.0
## Seconds between the death and the blast, so chains can be seen running.
@export var fuse: float = 0.15
@export var blast_scene: PackedScene = preload("res://scenes/impact.tscn")


class Blast:
	var at: Vector3
	var damage: float
	var left: float


var _blasts: Array[Blast] = []


func _ready() -> void:
	system.wave_spawner.enemy_spawned.connect(_watch)
	for enemy in enemies():
		_watch(enemy)


func _watch(enemy: Enemy) -> void:
	enemy.died.connect(_on_died)


func _on_died(enemy: Enemy) -> void:
	if not enemy.is_burning() and enemy.killed_by != Damage.Type.FIRE:
		return
	var blast := Blast.new()
	blast.at = enemy.aim_point()
	blast.damage = enemy.max_health * health_share
	blast.left = fuse
	_blasts.append(blast)


func _physics_process(delta: float) -> void:
	if _blasts.is_empty():
		return
	var due: Array[Blast] = []
	for blast in _blasts:
		blast.left -= delta
		if blast.left <= 0.0:
			due.append(blast)
	# Those it kills light fuses of their own.
	_blasts = _blasts.filter(func(blast: Blast) -> bool: return not due.has(blast))
	for blast in due:
		_go_off(blast)


func _go_off(blast: Blast) -> void:
	var radius := radius_cells * HexGrid.SQRT3 * system.road_builder().map.grid.hex_size
	for enemy in enemies():
		if enemy.aim_point().distance_to(blast.at) <= radius:
			enemy.ignite(burn_dps, burn_seconds)
			enemy.take_damage(blast.damage, Damage.Type.FIRE)
	var burst := blast_scene.instantiate() as Impact
	burst.radius = radius
	add_child(burst)
	burst.global_position = blast.at
