class_name NetTower
extends Tower

signal netted(caught: Array[Enemy])

@export_group("Net")
## Seconds everyone in a net is held in place.
@export var hold_seconds: float = 1.0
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
	net.landed.connect(drop_net.bind(splash_cells))
	return net


func throw_at(target: Enemy) -> void:
	if dormant or is_out():
		return
	_aim_at(target)
	_fire(target)
	fired.emit()


func catch_late(enemy: Enemy) -> void:
	enemy.take_damage(damage, damage_type, true, tally)
	_catch(enemy)


func drop_net(point: Vector3, cells: float) -> void:
	var caught := Enemy.near(point, cells * cell_length)
	_leave_net(point, caught)
	if caught.is_empty() or caught.any(func(enemy: Enemy) -> bool: return enemy.cuts_nets):
		return
	_hurt_crowd(caught)
	for enemy in caught:
		_catch(enemy)
	caught = caught.filter(func(enemy: Enemy) -> bool: return enemy.is_alive())
	if not caught.is_empty():
		netted.emit(caught)


func _leave_net(point: Vector3, caught: Array[Enemy]) -> void:
	for mod in mods:
		var lying := mod as NetMod
		if lying == null or lying.lie_seconds <= 0.0:
			continue
		var net := lying.lying_scene.instantiate() as LyingNet
		get_parent().add_child(net)
		net.lie(self, point, lying.lie_seconds, caught)


func _hurt_crowd(caught: Array[Enemy]) -> void:
	for mod in mods:
		var barbed := mod as NetMod
		if barbed == null or barbed.crowd_share <= 0.0:
			continue
		var others := mini(caught.size(), barbed.most_caught) - 1
		for enemy in caught:
			if others > 0 and enemy.is_alive():
				enemy.take_damage(damage * barbed.crowd_share * others, damage_type, true, tally)


func _catch(enemy: Enemy) -> void:
	if not enemy.is_alive():
		return
	if haul_cells > 0.0:
		enemy.pull_back(haul_cells)
	enemy.slow(0.0, hold_seconds)
	enemy.expose(exposure, hold_seconds + 1.0)
	if limp_factor < 1.0:
		enemy.slow(limp_factor, hold_seconds + limp_seconds)
	if enemy.bring_down(grounded_seconds):
		var hurt: Array[Enemy] = [enemy]
		if crash_cells > 0.0:
			hurt = Enemy.near(enemy.global_position, crash_cells * cell_length)
		for other in hurt:
			other.take_damage(fall_damage, Damage.Type.NONE, false, tally, false)


func stat_rows() -> Array[PackedStringArray]:
	var rows := super()
	rows.append(["Holds for", "%s s" % _short(hold_seconds)])
	rows.append(["Fliers down for", "%s s" % _short(grounded_seconds)])
	return rows
