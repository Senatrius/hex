class_name ChainTower
extends Tower
## Chain lightning: strikes the best enemy in its target cells, then jumps to
## the nearest enemy within `jump_reach`, and on from there, up to `jumps`
## times, each hit weaker. Weak against spread-out enemies, strong against
## bunched ones (squads, slows, pins and holds bunch them). Jumps may leave the
## target cells.
##
## With `continuous` (the Inductance upgrade) the strikes become one steady
## arc: it strikes every fire_interval (short), stays on its target until that
## dies or leaves, and hits harder the longer it does.

## Emitted when a strike's chain is worked out, before any damage. Listeners
## (combos such as Conductive mud) may add enemies to `extra`: each takes one
## jump's damage, and a bolt reaches it from the nearest enemy in the chain.
signal chaining(chain: Array[Enemy], extra: Array[Enemy])

## Jumps after the first strike.
@export_range(0, 10) var jumps: int = 4
## Each jump's damage as a share of the one before.
@export_range(0.1, 1.0, 0.05) var damage_falloff: float = 0.8
## How far a jump reaches, in cells, from enemy to enemy.
@export_range(0.0, 4.0, 0.1) var jump_reach: float = 1.5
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
## One steady arc instead of separate strikes.
@export var continuous: bool = false
## How much more a steady arc does once it has built up, as a share of its
## damage, and the seconds on one target that takes.
@export_range(0.0, 5.0, 0.05) var arc_growth: float = 1.0
@export_range(0.1, 10.0, 0.1) var arc_growth_seconds: float = 2.5
@export_group("")

## Seconds before a steady arc can hold an enemy in place again (separate
## strikes are far enough apart).
const ARC_STUN_PAUSE := 1.5
## Seconds a steady arc keeps one shape.
const ARC_FLICKER := 0.05

var _bolt: MeshInstance3D
var _bolt_left := 0.0
var _material: StandardMaterial3D
## The steady arc: the enemy it is on, seconds on it, its links ([from or null
## for the tower, to]) and the seconds they still show.
var _held: Enemy
var _held_seconds := 0.0
var _links: Array[Array] = []
var _links_left := 0.0
## When each enemy may be held in place again (instance id → seconds left).
var _stun_waits: Dictionary[int, float] = {}
var _shape := RandomNumberGenerator.new()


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
	if continuous:
		_show_arc(delta)
	elif _bolt_left > 0.0:
		_bolt_left -= delta
		_material.albedo_color.a = clampf(_bolt_left / bolt_time, 0.0, 1.0)
		if _bolt_left <= 0.0:
			_bolt.mesh = null


func _attack() -> bool:
	var starts := find_targets(chains)
	if starts.is_empty():
		_held = null
		_held_seconds = 0.0
		return false
	if continuous:
		_hold(starts)
	# Turn first, so a muzzle on the turret is where the bolt starts.
	_aim_at(starts[0])
	var from := muzzle_position()
	var paths: Array = []
	_links.clear()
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
		var before: Enemy = null
		for enemy in chain:
			points.append(enemy.aim_point())
			_links.append([before, enemy])
			before = enemy
		paths.append(points)
		for enemy in extra:
			var source := _nearest(chain, enemy)
			paths.append([source.aim_point(), enemy.aim_point()] as Array[Vector3])
			_links.append([source, enemy])
		strikes.append([chain, extra])
	# Damage after working out the chains: a kill frees the enemy.
	var power := damage * _arc_factor()
	for strike: Array in strikes:
		var hit := power
		for enemy: Enemy in strike[0]:
			_strike(enemy, hit)
			hit *= damage_falloff
		for enemy: Enemy in strike[1]:
			_strike(enemy, power * damage_falloff)
	if continuous:
		# Until the next strike and a little over, so it never blinks.
		_links_left = fire_interval * 1.5
	else:
		_draw_bolt(paths, bolt_width)
		_bolt_left = bolt_time
		_material.albedo_color.a = 1.0
	return true


## Keeps the steady arc on the enemy it is on for as long as it can reach it:
## puts it first in `starts`, and counts the time.
func _hold(starts: Array[Enemy]) -> void:
	if is_instance_valid(_held) and _held.is_alive() and _targets.has(_held.cell):
		_held_seconds += fire_interval
		if starts[0] != _held:
			starts.erase(_held)
			starts.push_front(_held)
			starts.resize(mini(starts.size(), chains))
	else:
		_held = starts[0]
		_held_seconds = 0.0


## What a steady arc's damage is multiplied by for the time it has held on.
func _arc_factor() -> float:
	return 1.0 + arc_growth * _arc_build_up() if continuous else 1.0


## How far a steady arc has built up, 0 to 1.
func _arc_build_up() -> float:
	return clampf(_held_seconds / arc_growth_seconds, 0.0, 1.0)


## Draws the steady arc again between its enemies where they are now, thicker
## as it builds up.
func _show_arc(delta: float) -> void:
	for id in _stun_waits.keys():
		_stun_waits[id] -= delta
		if _stun_waits[id] <= 0.0:
			_stun_waits.erase(id)
	_links_left -= delta
	var paths: Array = []
	if _links_left > 0.0 and not dormant:
		for link in _links:
			# Untyped: any of them may be gone by now.
			var to: Variant = link[1]
			var from: Variant = link[0]
			if not is_instance_valid(to) or (from != null and not is_instance_valid(from)):
				continue
			paths.append([muzzle_position() if from == null else (from as Enemy).aim_point(),
					(to as Enemy).aim_point()] as Array[Vector3])
	if paths.is_empty():
		_bolt.mesh = null
		return
	@warning_ignore("integer_division")
	_shape.seed = hash(Time.get_ticks_msec() / int(ARC_FLICKER * 1000.0))
	_material.albedo_color.a = 1.0
	_draw_bolt(paths, bolt_width * (1.0 + 0.7 * _arc_build_up()))


func _strike(enemy: Enemy, amount: float) -> void:
	if not is_instance_valid(enemy) or not enemy.is_alive():
		return
	if stun_seconds > 0.0 and not _stun_waits.has(enemy.get_instance_id()):
		enemy.slow(0.0, stun_seconds)
		if continuous:
			_stun_waits[enemy.get_instance_id()] = ARC_STUN_PAUSE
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
## enemy not hit yet within jump_reach. Enemies in `skip` (struck by another chain) are never jumped to.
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
		var best_distance := jump_reach * cell_length
		for enemy in enemies:
			if hit.has(enemy):
				continue
			var gap := enemy.global_position - current.global_position
			var apart := Vector2(gap.x, gap.z).length()
			if apart <= best_distance:
				best = enemy
				best_distance = apart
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
## points), `share` of a cell wide.
func _draw_bolt(paths: Array, share: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var width := share * cell_length
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array[Vector3] in paths:
		_add_bolt(mesh, path, camera, width)
	mesh.surface_end()
	_bolt.mesh = mesh
	_bolt.global_transform = Transform3D.IDENTITY


func _add_bolt(mesh: ImmediateMesh, points: Array[Vector3], camera: Camera3D, width: float) -> void:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		# Two kinks per segment.
		var kinked: Array[Vector3] = [a]
		for k in [1, 2]:
			var along := a.lerp(b, k / 3.0)
			var jitter := Vector3(_shape.randf() - 0.5, _shape.randf() - 0.5,
					_shape.randf() - 0.5) * a.distance_to(b) * 0.12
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
	if continuous:
		var per_second := damage / fire_interval
		return "steady arc, %s damage per second, up to %s on one target, %d jumps at %d%%" % [
				_short(per_second), _short(per_second * (1.0 + arc_growth)), jumps,
				roundi(damage_falloff * 100.0)]
	return "%s, %d jumps at %d%%" % [super(), jumps, roundi(damage_falloff * 100.0)]
