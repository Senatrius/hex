class_name NetTower
extends Tower
## Net thrower: lobs a net that hurts and tangles everyone it lands on for a
## moment. Fliers in it crash and stay on the ground for a while, where sprays,
## rollers, spikes and fire can reach them. Goes for fliers first unless told
## otherwise.

## A net caught `caught` (never empty). Combos listen to this.
signal netted(caught: Array[Enemy])

@export_group("Net")
## Seconds everyone in a net is held in place.
@export var hold_seconds: float = 0.8
## Seconds a flier stays on the ground.
@export var grounded_seconds: float = 4.0
## Damage a flier takes as it hits the ground, whatever its defences.
@export var fall_damage: float = 5.0

@export_group("Upgrades")
## Speed of everyone caught once the net lets go, as a share of normal, for
## limp_seconds (1 = no slow).
@export_range(0.0, 1.0, 0.05) var limp_factor: float = 1.0
@export var limp_seconds: float = 3.0
## What damage from everything is multiplied by for those in the net.
@export var exposure: float = 1.0
## Cells everyone caught is hauled back down the road.
@export var haul_cells: float = 0.0
## A crashing flier does its fall damage to everyone this near, in cells (0 =
## only itself).
@export var crash_cells: float = 0.0
@export_group("")


func _fire(target: Enemy) -> Projectile:
	var net := super(target)
	net.landed.connect(_on_net_landed)
	return net


func _on_net_landed(point: Vector3) -> void:
	var caught := _enemies_near(point, splash_cells)
	if caught.is_empty() or caught.any(func(enemy: Enemy) -> bool: return enemy.cuts_nets):
		return
	for enemy in caught:
		_catch(enemy)
	caught = caught.filter(func(enemy: Enemy) -> bool: return enemy.is_alive())
	if not caught.is_empty():
		netted.emit(caught)


func _catch(enemy: Enemy) -> void:
	if not enemy.is_alive():
		# Another one crashed on it.
		return
	if haul_cells > 0.0:
		enemy.pull_back(haul_cells)
	enemy.slow(0.0, hold_seconds)
	enemy.expose(exposure, hold_seconds + 1.0)
	if limp_factor < 1.0:
		# Just after the hold: a weaker slow is ignored while a stronger one
		# lasts.
		get_tree().create_timer(hold_seconds + 0.1, false).timeout.connect(_limp.bind(enemy.get_instance_id()))
	if enemy.bring_down(grounded_seconds):
		var hurt: Array[Enemy] = [enemy]
		if crash_cells > 0.0:
			hurt = _enemies_near(enemy.global_position, crash_cells)
		for other in hurt:
			other.take_damage(fall_damage, Damage.Type.NONE, false)


func _limp(id: int) -> void:
	# It may have died in the net.
	var enemy := instance_from_id(id) as Enemy
	if enemy != null and enemy.is_alive():
		enemy.slow(limp_factor, limp_seconds)


func _enemies_near(point: Vector3, cells: float) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var centre := Vector2(point.x, point.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and centre.distance_to(
				Vector2(enemy.global_position.x, enemy.global_position.z)) <= cells * cell_length:
			near.append(enemy)
	return near


func stat_summary() -> String:
	return "%s, holds %s s, fliers grounded %s s" % [super(), _short(hold_seconds), _short(grounded_seconds)]
