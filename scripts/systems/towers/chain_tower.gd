class_name ChainTower
extends Tower
## Chain lightning: strikes the best enemy in its target cells, then jumps to
## an enemy on the same cell or a neighbouring one, and on from there, up to
## `jumps` times, each hit weaker. Weak against spread-out enemies, strong
## against bunched ones (slows, pins and holds bunch them). Jumps may leave the
## target cells.

## Emitted when a strike's chain is worked out, before any damage. Listeners
## (combos such as Conductive mud) may add enemies to `extra`: each takes one
## jump's damage, and a bolt reaches it from the nearest enemy in the chain.
signal chaining(chain: Array[Enemy], extra: Array[Enemy])

## Jumps after the first strike.
@export_range(0, 10) var jumps: int = 4
## Each jump's damage as a share of the one before.
@export_range(0.1, 1.0, 0.05) var damage_falloff: float = 0.8
## How far a jump reaches, in cells (1: the same or a neighbouring cell).
@export_range(0, 3) var jump_cells: int = 1
@export var bolt_color: Color = Color(0.55, 0.85, 1.0)
## Seconds a bolt stays on screen.
@export var bolt_time: float = 0.15
## Bolt width, as a share of a cell.
@export var bolt_width: float = 0.03

@export_group("Upgrades")
## Seconds every enemy struck is held in place (0 = none).
@export var stun_seconds: float = 0.0
## Separate chains per strike, each starting on a different enemy in its
## cells (the best ones first).
@export_range(1, 4) var chains: int = 1
@export_group("")

var _bolt: MeshInstance3D
var _bolt_left := 0.0
var _material: StandardMaterial3D


func _init() -> void:
	# Its kind of damage, unless its scene says otherwise.
	damage_type = Damage.Type.SHOCK


func _ready() -> void:
	super()
	_bolt = MeshInstance3D.new()
	_bolt.name = "Bolt"
	_bolt.top_level = true
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = bolt_color
	_bolt.material_override = _material
	add_child(_bolt)


func _process(delta: float) -> void:
	super(delta)
	if _bolt_left > 0.0:
		_bolt_left -= delta
		_material.albedo_color.a = clampf(_bolt_left / bolt_time, 0.0, 1.0)
		if _bolt_left <= 0.0:
			_bolt.mesh = null


func _attack() -> bool:
	var starts := find_targets(chains)
	if starts.is_empty():
		return false
	# Turn first, so a muzzle on the turret is where the bolt starts.
	_aim_at(starts[0])
	var from := muzzle_position()
	var paths: Array = []
	var strikes: Array = []  # [chain, extra] per chain
	var struck: Dictionary[Enemy, bool] = {}
	for start in starts:
		if struck.has(start):
			continue
		var chain := chain_from(start, struck)
		var extra: Array[Enemy] = []
		chaining.emit(chain, extra)
		for enemy in chain:
			struck[enemy] = true
		var points: Array[Vector3] = [from]
		for enemy in chain:
			points.append(enemy.aim_point())
		paths.append(points)
		for enemy in extra:
			paths.append([_nearest(chain, enemy).aim_point(), enemy.aim_point()] as Array[Vector3])
		strikes.append([chain, extra])
	# Damage after working out the chains: a kill frees the enemy.
	for strike: Array in strikes:
		var hit := damage
		for enemy: Enemy in strike[0]:
			_strike(enemy, hit)
			hit *= damage_falloff
		for enemy: Enemy in strike[1]:
			_strike(enemy, damage * damage_falloff)
	_draw_bolt(paths)
	return true


func _strike(enemy: Enemy, amount: float) -> void:
	if not is_instance_valid(enemy) or not enemy.is_alive():
		return
	if stun_seconds > 0.0:
		enemy.slow(0.0, stun_seconds)
	enemy.take_damage(amount, damage_type)


## The enemy of `chain` closest to `enemy`.
static func _nearest(chain: Array[Enemy], enemy: Enemy) -> Enemy:
	var best := chain[0]
	for other in chain:
		if other.global_position.distance_squared_to(enemy.global_position) \
				< best.global_position.distance_squared_to(enemy.global_position):
			best = other
	return best


## The enemies a strike on `start` hits, in order: from each, the nearest
## enemy not hit yet within jump_cells cells (the one furthest along the road
## on a tie). Enemies in `skip` (struck by another chain) are never jumped to.
func chain_from(start: Enemy, skip: Dictionary[Enemy, bool] = {}) -> Array[Enemy]:
	var chain: Array[Enemy] = [start]
	var hit: Dictionary[Enemy, bool] = skip.duplicate()
	hit[start] = true
	var enemies: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			enemies.append(enemy)
	var current := start
	var jumps_left := jumps
	while true:
		var best: Enemy = null
		var best_steps := jump_cells + 1
		for enemy in enemies:
			if hit.has(enemy):
				continue
			var steps := HexGrid.distance(current.cell, enemy.cell)
			if steps < best_steps or (steps == best_steps and best != null
					and enemy.remaining_distance() < best.remaining_distance()):
				best = enemy
				best_steps = steps
		if best == null:
			break
		if not _is_free_jump(best):
			if jumps_left == 0:
				break
			jumps_left -= 1
		chain.append(best)
		hit[best] = true
		current = best
	return chain


func _is_free_jump(enemy: Enemy) -> bool:
	for mod in mods:
		if mod.is_free_jump(self, enemy):
			return true
	return false


## Jagged ribbons, facing the camera, through each of `paths` (arrays of
## points).
func _draw_bolt(paths: Array) -> void:
	var camera := get_viewport().get_camera_3d()
	var width := bolt_width * cell_length
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array[Vector3] in paths:
		_add_bolt(mesh, path, camera, width)
	mesh.surface_end()
	_bolt.mesh = mesh
	_bolt.global_transform = Transform3D.IDENTITY
	_bolt_left = bolt_time
	_material.albedo_color.a = 1.0


func _add_bolt(mesh: ImmediateMesh, points: Array[Vector3], camera: Camera3D, width: float) -> void:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		# Two kinks per segment.
		var kinked: Array[Vector3] = [a]
		for k in [1, 2]:
			var along := a.lerp(b, k / 3.0)
			var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * a.distance_to(b) * 0.12
			kinked.append(along + jitter)
		kinked.append(b)
		for j in range(1, kinked.size()):
			var p := kinked[j - 1]
			var q := kinked[j]
			var to_camera := (camera.global_position - p) if camera != null else Vector3.UP
			var side := (q - p).cross(to_camera).normalized() * width * 0.5
			mesh.surface_add_vertex(p - side)
			mesh.surface_add_vertex(p + side)
			mesh.surface_add_vertex(q + side)
			mesh.surface_add_vertex(p - side)
			mesh.surface_add_vertex(q + side)
			mesh.surface_add_vertex(q - side)


func stat_summary() -> String:
	return "%s, %d jumps at %d%%" % [super(), jumps, roundi(damage_falloff * 100.0)]
