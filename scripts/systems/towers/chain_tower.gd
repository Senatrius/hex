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
##
## A lightning rod on the road near it (LightningRod) is always struck first,
## as long as an enemy is close to the rod, and the lightning jumps on from there.
##
## In a Thunderstorm it catches lightning that comes down near it and stores it
## (store_bolt()). A stored bolt goes off with one of its next strikes and runs
## through everyone it can jump to, however many there are.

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
@export_group("Stored bolts")
## Bolts it can hold at once.
@export_range(1, 10) var most_stored: int = 3
## What a stored bolt does to each enemy, in seconds' worth of the tower's own
## damage.
@export var bolt_seconds: float = 6.0
## It keeps a bolt until it would run through this many enemies, or until it
## has had something to shoot at for bolt_patience seconds.
@export_range(1, 20) var bolt_wants: int = 3
@export var bolt_patience: float = 4.0
@export_group("")

## Seconds a stored bolt stays on screen, and how much wider it is.
const BURST_SECONDS := 0.4
## The most a jump can do, as a multiple of the first strike (see
## TowerMod.jump_gain()).
const MOST_JUMP_POWER := 3.0
const BURST_WIDTH := 2.2
## Seconds the sparks round a tower with a stored bolt keep one shape.
const SPARK_FLICKER := 0.07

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
## Bolts it holds, and how long it has had a target for the next one.
var stored := 0
var _bolt_waited := 0.0
var _burst: MeshInstance3D
var _burst_left := 0.0
var _sparks: MeshInstance3D
var _spark_wait := 0.0


func _init() -> void:
	# Its kind of damage, unless its scene says otherwise.
	damage_type = Damage.Type.SHOCK


func _ready() -> void:
	super()
	_bolt = LightningMesh.make_node(bolt_color)
	_bolt.name = "Bolt"
	_material = _bolt.material_override
	add_child(_bolt)
	_burst = LightningMesh.make_node(bolt_color.lightened(0.5))
	add_child(_burst)
	_sparks = LightningMesh.make_node(bolt_color.lightened(0.3))
	add_child(_sparks)


func _physics_process(delta: float) -> void:
	super(delta)
	if continuous:
		_show_arc(delta)
	elif _bolt_left > 0.0:
		_bolt_left -= delta
		_material.albedo_color.a = clampf(_bolt_left / bolt_time, 0.0, 1.0)
		if _bolt_left <= 0.0:
			_bolt.mesh = null
	if _burst_left > 0.0:
		_burst_left -= delta
		(_burst.material_override as StandardMaterial3D).albedo_color.a = clampf(_burst_left / BURST_SECONDS, 0.0, 1.0)
		if _burst_left <= 0.0:
			_burst.mesh = null
	if stored > 0 or _sparks.mesh != null:
		_show_sparks(delta)


## Takes in a bolt from the sky. One too many just goes into the ground.
func store_bolt() -> void:
	stored = mini(stored + 1, most_stored)


## Lets a stored bolt go if it is worth it: through every enemy it can jump to
## from the best one in reach.
func _consider_release() -> void:
	var targets := find_targets(1)
	if targets.is_empty():
		return
	var chain := chain_from(targets[0], {}, true)
	_bolt_waited += fire_interval
	if chain.size() < bolt_wants and _bolt_waited < bolt_patience:
		return
	stored -= 1
	_bolt_waited = 0.0
	var points: Array[Vector3] = [muzzle_position()]
	for enemy in chain:
		points.append(enemy.aim_point())
	_burst.mesh = LightningMesh.build([points], bolt_width * BURST_WIDTH * cell_length,
			get_viewport().get_camera_3d(), _shape, 4, 0.13)
	_burst.global_transform = Transform3D.IDENTITY
	_burst_left = BURST_SECONDS
	var power := damage / fire_interval * bolt_seconds
	for enemy in chain:
		_strike(enemy, power)


## Sparks jumping off its tip, more for every bolt it holds.
func _show_sparks(delta: float) -> void:
	_spark_wait -= delta
	if _spark_wait > 0.0:
		return
	_spark_wait = SPARK_FLICKER
	var paths: Array = []
	var from := muzzle_position()
	for i in stored * 4:
		var away := Vector3(_shape.randf_range(-1.0, 1.0), _shape.randf_range(-0.3, 1.0),
				_shape.randf_range(-1.0, 1.0)).normalized()
		paths.append([from, from + away * _shape.randf_range(0.12, 0.36) * cell_length] as Array[Vector3])
	_sparks.mesh = null if paths.is_empty() else LightningMesh.build(paths,
			bolt_width * 0.45 * cell_length, get_viewport().get_camera_3d(), _shape, 3, 0.13)
	_sparks.global_transform = Transform3D.IDENTITY


func _attack() -> bool:
	if stored > 0:
		_consider_release()
	var starts := find_targets(chains)
	var rod := _rod()
	if rod != null:
		var first := rod.nearest_enemy()
		starts.erase(first)
		starts.push_front(first)
		starts.resize(mini(starts.size(), chains))
	if starts.is_empty():
		_held = null
		_held_seconds = 0.0
		return false
	if continuous:
		_hold(starts, rod)
	# Turn first, so a muzzle on the turret is where the bolt starts.
	if rod == null:
		_aim_at(starts[0])
	var from := muzzle_position()
	var paths: Array = []
	_links.clear()
	var strikes: Array[Array] = []
	var struck: Dictionary[Enemy, bool] = {}
	for start in starts:
		if struck.has(start):
			continue
		var by_rod := rod != null and start == starts[0]
		var chain := chain_from(start, struck, false, rod.more_jumps if by_rod else 0)
		for enemy in chain:
			struck[enemy] = true
		var points: Array[Vector3] = [from]
		var before: Node3D = null
		if by_rod:
			points.append(rod.global_position)
			_links.append([null, rod])
			before = rod
		for enemy in chain:
			points.append(enemy.aim_point())
			_links.append([before, enemy])
			before = enemy
		paths.append(points)
		strikes.append(chain)
	# Damage after working out the chains: a kill frees the enemy.
	var power := damage * _arc_factor()
	var gain := _jump_gain()
	for chain in strikes:
		var hit := power
		for i in chain.size():
			# Worked out before the strike: that may free the enemy.
			var enemy: Enemy = chain[i]
			if i > 0 and gain > 0.0:
				hit = minf(hit * (damage_falloff + gain), power * MOST_JUMP_POWER)
			elif i > 0 and not enemy.conducts():
				hit *= damage_falloff
			_strike(enemy, hit)
	var hit_too: Array[Enemy] = []
	for mod in mods:
		hit_too.append_array(mod.on_lightning(self, struck.keys(), power))
	for enemy in hit_too:
		# A spark coming down on each.
		if not continuous:
			paths.append([enemy.aim_point() + Vector3.UP * 0.8 * cell_length, enemy.aim_point()] as Array[Vector3])
	if continuous:
		# Until the next strike and a little over, so it never blinks.
		_links_left = fire_interval * 1.5
	else:
		_draw_bolt(paths, bolt_width)
		_bolt_left = bolt_time
		_material.albedo_color.a = 1.0
	return true


## Keeps the steady arc on the enemy it is on for as long as it can reach it:
## puts it first in `starts`, and counts the time. Only one that draws fire
## pulls it away.
func _hold(starts: Array[Enemy], rod: LightningRod) -> void:
	if is_instance_valid(_held) and _held.is_alive() \
			and (rod.is_close(_held) if rod != null else _targets.has(_held.cell)) \
			and (_held.draws_fire or not starts[0].draws_fire):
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
			paths.append([muzzle_position() if from == null else _point_of(from),
					_point_of(to)] as Array[Vector3])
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
	enemy.take_damage(amount, damage_type, true, tally)


## Where lightning meets `node`, an enemy or a rod.
static func _point_of(node: Node3D) -> Vector3:
	return node.global_position if node is LightningRod else (node as Enemy).aim_point()


## The nearest rod it strikes first: one in its reach with an enemy close to it.
func _rod() -> LightningRod:
	var best: LightningRod = null
	for node in get_tree().get_nodes_in_group(LightningRod.GROUP):
		var rod := node as LightningRod
		if rod == null or rod.is_queued_for_deletion() or not rod.draws_from(cell) or rod.nearest_enemy() == null:
			continue
		if best == null or HexGrid.distance(rod.hex, cell) < HexGrid.distance(best.hex, cell):
			best = rod
	return best


func _jump_gain() -> float:
	var gain := 0.0
	for mod in mods:
		gain += mod.jump_gain()
	return gain


## The enemies a strike on `start` hits, in order: from each, the nearest
## enemy not hit yet within jump_reach (further for a wet one). Enemies in
## `skip` (struck by another chain) are never jumped to. `without_end`: for as
## long as there is one near enough, not just `jumps` times (and `more_jumps`).
func chain_from(start: Enemy, skip: Dictionary[Enemy, bool] = {}, without_end := false,
		more_jumps := 0) -> Array[Enemy]:
	var chain: Array[Enemy] = [start]
	var hit: Dictionary[Enemy, bool] = skip.duplicate()
	hit[start] = true
	var enemies: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			enemies.append(enemy)
	var current := start
	var jumps_left := jumps + more_jumps
	while true:
		var best: Enemy = null
		var best_distance := INF
		for enemy in enemies:
			if hit.has(enemy):
				continue
			var gap := enemy.global_position - current.global_position
			var apart := Vector2(gap.x, gap.z).length()
			var reach := jump_reach + enemy.lightning_leap()
			if apart <= reach * cell_length and apart < best_distance:
				best = enemy
				best_distance = apart
		if best == null:
			break
		if not without_end and not _is_free_jump(best):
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
	_bolt.mesh = LightningMesh.build(paths, share * cell_length,
			get_viewport().get_camera_3d(), _shape)
	_bolt.global_transform = Transform3D.IDENTITY


func stat_rows() -> Array[PackedStringArray]:
	var rows := super()
	if continuous:
		var per_second := damage / fire_interval
		rows = [["Damage", "%s per second" % _short(per_second)],
				["On one target, up to", _short(per_second * (1.0 + arc_growth))]]
	rows.append(["Jumps", "%d, %d%% each" % [jumps, roundi((damage_falloff + _jump_gain()) * 100.0)]])
	return rows
