class_name SprayerTower
extends Tower
## Sprayer: doesn't hurt anyone at first. It showers everyone round it with a liquid
## that sticks (see Liquid and Coating), changing how they move and what other
## towers do to them. Water at first; an upgrade picks what else to spray.

@export var liquid: Liquid
## How fast it covers enemies, as a multiple of the liquid's own rate.
@export var flow: float = 1.0
## Seconds it takes to wear off an enemy that is out of the spray.
@export var wear_seconds: float = 3.0
## Damage per second of its liquid's fire, if that burns.
@export var burn_dps: float = 2.5

@export_group("Upgrades")
## Cells past its own where enemies dripping with its liquid leave puddles,
## which cover others at trail_flow of its rate for trail_seconds.
@export_range(0, 6) var trail_cells: int = 0
@export var trail_seconds: float = 4.0
@export var trail_flow: float = 0.5
## Seconds longer it stops the covered for.
@export var stop_extra: float = 0.0
## Share of the damage a stopped enemy takes that every other one it has
## stopped within a cell takes too.
@export var shared_damage: float = 0.0
## Share of its full health an enemy loses getting loose (bosses a fifth).
@export var tear_share: float = 0.0
## Fliers it covers stay on the ground this long.
@export var grounded_seconds: float = 4.0
## Cells an enemy slides back the moment it is covered, and how long it is
## down.
@export var slip_cells: float = 0.0
@export var slip_seconds: float = 0.6
## Seconds the ground burns where a burning enemy walks through its cells.
@export var puddle_fire_seconds: float = 0.0
## What burning enemies in its cells take from everything (1 = normal).
@export var smoke_exposure: float = 1.0
## Seconds' worth of burning everyone within a cell takes at once when an
## enemy covered in its liquid catches fire.
@export var flash_seconds: float = 0.0
## Share of its full health a stopped enemy killed does to those within a
## cell, as it bursts.
@export var shatter_share: float = 0.0
## Share of a full cover that jumps to those within a cell of an enemy it
## stops.
@export var snap_share: float = 0.0
## What enemies it has stopped take from everything (1 = normal).
@export var stop_exposure: float = 1.0
## Enemies with this share of their health or less die as it stops them (not
## bosses).
@export_range(0.0, 1.0, 0.05) var finish_share: float = 0.0
## The burning ground.
@export var fire_scene: PackedScene = preload("res://scenes/ground_fire.tscn")

@export_group("Look")
## The jets, all turning together. Their speed is set so drops come down in
## its cells.
@export var jets: Array[CPUParticles3D] = []
## Turns per second.
@export var spin: float = 0.45
## Seconds the spray keeps going after the last enemy.
@export var spray_linger: float = 0.6
## Drop size, in cells (the particle mesh should be 1 unit across).
@export var drop_cells: float = 0.016
## Puddle radius, as a share of a hex's size, and how solid puddles look.
@export_range(0.3, 1.0, 0.05) var puddle_size: float = 0.8
@export_range(0.0, 1.0, 0.05) var puddle_opacity: float = 0.22
@export_group("")

## Reach of everything that passes between neighbours, in cells.
const NEAR_CELLS := 1.0
## Seconds between two looks at the trail.
const TRAIL_INTERVAL := 0.1
## How covered an enemy must be to drip.
const DRIPPING := 0.4

var _spray := Spray.new()
var _spray_left := 0.0
var _puddles: MultiMeshInstance3D
var _trail_puddles: MultiMeshInstance3D
## Road cells puddles may lie on past its own, and the seconds left of those
## that do.
var _trail_reach: Dictionary[Vector2i, bool] = {}
var _trail: Dictionary[Vector2i, float] = {}
var _trail_wait := 0.0
var _fires: CellFires
## Set while passing damage on, so it isn't passed on again.
var _sharing := false


func _init() -> void:
	damage_type = Damage.Type.NONE
	# It falls on the road: fliers pass over it.
	hits_fliers = false


## It doesn't pick targets.
func chooses_targets() -> bool:
	return false


func _ready() -> void:
	super()
	for jet in jets:
		jet.emitting = false
	_update_look()


func _targets_changed() -> void:
	if is_inside_tree():
		_update_look()


func _process(delta: float) -> void:
	super(delta)
	_spray_left = maxf(_spray_left - delta, 0.0)
	for jet in jets:
		jet.emitting = _spray_left > 0.0 and not dormant
		if jet.emitting:
			jet.rotate_y(TAU * spin * delta)
	if trail_cells > 0 and not dormant:
		_trail_wait -= delta
		if _trail_wait <= 0.0:
			_trail_wait += TRAIL_INTERVAL
			_update_trail()


func _attack() -> bool:
	var under := enemies_in_range()
	if under.is_empty():
		return false
	_update_spray()
	for enemy in under:
		# One before it may have taken it along.
		if enemy.is_alive():
			_coat(enemy, _spray.share_in(fire_interval))
		if enemy.is_alive() and enemy.is_burning():
			if smoke_exposure > 1.0:
				enemy.expose(smoke_exposure, fire_interval + 0.2)
			if puddle_fire_seconds > 0.0:
				_burn_puddle(enemy)
	_spray_left = spray_linger
	return true


## The spray as the tower's stats are now.
func _update_spray() -> void:
	_spray.liquid = liquid
	_spray.flow = flow
	_spray.wear_seconds = wear_seconds
	_spray.burn_dps = burn_dps
	_spray.stop_extra = stop_extra


func _coat(enemy: Enemy, share: float) -> void:
	if flash_seconds > 0.0 and not enemy.caught_fire.is_connected(_on_caught_fire):
		enemy.caught_fire.connect(_on_caught_fire)
	if enemy.coat(_spray, share):
		_on_covered(enemy)


## Its liquid has just covered `enemy`, and stopped it if it does that.
func _on_covered(enemy: Enemy) -> void:
	if slip_cells > 0.0:
		enemy.pull_back(slip_cells)
		enemy.slow(0.0, slip_seconds)
	if not enemy.coating.is_stopping():
		return
	var stopped := liquid.stop_seconds + stop_extra
	enemy.bring_down(maxf(grounded_seconds, stopped))
	if finish_share > 0.0 and not enemy.boss and enemy.health <= enemy.max_health * finish_share:
		_shatter(enemy)
		enemy.take_damage(enemy.max_health * 100.0, Damage.Type.NONE, false)
		return
	if stop_exposure > 1.0:
		enemy.expose(stop_exposure, stopped)
	if shared_damage > 0.0 and not enemy.hurt.is_connected(_on_stopped_hurt):
		enemy.hurt.connect(_on_stopped_hurt)
	if shatter_share > 0.0 and not enemy.died.is_connected(_on_covered_died):
		enemy.died.connect(_on_covered_died)
	if tear_share > 0.0:
		get_tree().create_timer(stopped, false).timeout.connect(_tear.bind(enemy.get_instance_id()))
	if snap_share > 0.0:
		for other in _near(enemy):
			_coat(other, snap_share)


## Everyone else within a cell of `enemy`.
func _near(enemy: Enemy) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var here := Vector2(enemy.global_position.x, enemy.global_position.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var other := node as Enemy
		if other != null and other != enemy and other.is_alive() and (hits_fliers or not other.flying) \
				and here.distance_to(Vector2(other.global_position.x, other.global_position.z)) \
				<= NEAR_CELLS * cell_length:
			near.append(other)
	return near


## Whether this tower's liquid has `enemy` stopped.
func _has_stopped(enemy: Enemy) -> bool:
	return enemy.coating != null and enemy.coating.spray == _spray and enemy.coating.is_stopping()


func _on_stopped_hurt(enemy: Enemy, amount: float) -> void:
	if _sharing or not _has_stopped(enemy):
		return
	_sharing = true
	for other in _near(enemy):
		if other.is_alive() and _has_stopped(other):
			other.take_damage(amount * shared_damage, Damage.Type.NONE, false)
	_sharing = false


func _on_covered_died(enemy: Enemy) -> void:
	if _has_stopped(enemy):
		_shatter(enemy)


## Ice flies: hurts and chills everyone near `enemy`.
func _shatter(enemy: Enemy) -> void:
	if shatter_share <= 0.0:
		return
	for other in _near(enemy):
		if other.is_alive():
			other.take_damage(enemy.max_health * shatter_share, Damage.Type.CRUSH)


func _on_caught_fire(enemy: Enemy) -> void:
	if enemy.coating == null or enemy.coating.spray != _spray:
		return
	var burst := burn_dps * flash_seconds
	for other in _near(enemy):
		# Those already burning had theirs: a packed squad must not multiply it.
		if other.is_alive() and not other.is_burning():
			other.take_damage(burst, Damage.Type.FIRE, false)
	enemy.take_damage(burst, Damage.Type.FIRE, false)


func _tear(id: int) -> void:
	# It may have died by now.
	var enemy := instance_from_id(id) as Enemy
	if enemy != null and enemy.is_alive():
		var share := tear_share * (0.2 if enemy.boss else 1.0)
		enemy.take_damage(enemy.max_health * share, Damage.Type.NONE, false)


## Sets the road `enemy` stands on alight.
func _burn_puddle(enemy: Enemy) -> void:
	if road == null or enemy.flying:
		return
	var spot := road.get_deck(enemy.cell) if enemy.on_deck() else road.get_cell(enemy.cell)
	if spot == null:
		return
	if _fires == null:
		_fires = CellFires.new(self, fire_scene)
	_fires.light(enemy.cell, road_cell_position(spot), cell_length, puddle_fire_seconds, burn_dps)


## Enemies dripping with its liquid leave puddles past its cells; puddles
## cover whoever walks through, and dry up.
func _update_trail() -> void:
	var before := _trail.keys()
	for hex: Vector2i in before:
		_trail[hex] -= TRAIL_INTERVAL
		if _trail[hex] <= 0.0:
			_trail.erase(hex)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying or not _trail_reach.has(enemy.cell):
			continue
		if _trail.has(enemy.cell):
			_coat(enemy, _spray.share_in(TRAIL_INTERVAL) * trail_flow)
		elif enemy.coating != null and enemy.coating.spray == _spray and enemy.coating.amount >= DRIPPING:
			_trail[enemy.cell] = trail_seconds
	if _trail.keys() != before:
		var hexes: Array[Vector2i] = []
		hexes.assign(_trail.keys())
		_trail_puddles = _draw_puddles(_trail_puddles, hexes)


## Works out where puddles may lie: up to trail_cells past its own cells.
func _update_trail_reach() -> void:
	_trail_reach.clear()
	if trail_cells <= 0:
		return
	var furthest := reach_pattern().reach + trail_cells
	for q in range(-furthest, furthest + 1):
		for r in range(-furthest, furthest + 1):
			var hex := cell + Vector2i(q, r)
			if HexGrid.distance(cell, hex) <= furthest and not _targets.has(hex):
				_trail_reach[hex] = true


## Sets the spray's colour and reach, and the puddles.
func _update_look() -> void:
	if liquid == null or grid == null:
		return
	var reach := reach_pattern().reach + 0.35
	for jet in jets:
		# From the top of the tower to the ground `reach` cells out.
		var time := jet.lifetime
		var out := reach * cell_length / time
		var fall := jet.gravity.length()
		var up := fall * time * 0.5 - (jet.global_position.y - global_position.y) / time
		jet.direction = Vector3(0.0, up, -out).normalized()
		jet.initial_velocity_max = Vector2(out, up).length()
		jet.initial_velocity_min = jet.initial_velocity_max * 0.45
		jet.scale_amount_min = drop_cells * cell_length
		jet.scale_amount_max = drop_cells * cell_length * 2.0
		jet.color = liquid.color
	_puddles = _draw_puddles(_puddles, target_cells())
	_update_trail_reach()


## A flat, see-through patch on each of `hexes` that is land, in place of
## `old`.
func _draw_puddles(old: MultiMeshInstance3D, hexes: Array[Vector2i]) -> MultiMeshInstance3D:
	if old != null:
		old.free()
	if puddle_opacity <= 0.0 or hexes.is_empty():
		return null
	var size := grid.hex_size
	var patch := CylinderMesh.new()
	patch.top_radius = puddle_size * size
	patch.bottom_radius = puddle_size * size
	patch.height = 0.02 * size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(liquid.color, puddle_opacity)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.15
	patch.material = material
	var cells: Array[Vector2i] = []
	for hex in hexes:
		if grid.has_hex(hex) and grid.get_height(hex) > 0:
			cells.append(hex)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = cells.size()
	for i in cells.size():
		# Just above the road, so it shows there too.
		var spot := cell_position(cells[i], true) + map_transform.basis.y.normalized() * 0.05 * size
		# A little turned per cell, so the patches don't look stamped.
		var turn := Basis(Vector3.UP, 0.15 * sin(cells[i].x * 1.7 + cells[i].y * 2.3))
		multimesh.set_instance_transform(i, Transform3D(map_transform.basis * turn, spot))
	var puddles := MultiMeshInstance3D.new()
	puddles.name = "Puddles"
	puddles.top_level = true
	puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puddles.multimesh = multimesh
	add_child(puddles)
	puddles.global_transform = Transform3D.IDENTITY
	return puddles


func stat_summary() -> String:
	var text := "%s: %s, covers in %s s" % [liquid.display_name, liquid.summary(),
			_short(liquid.fill_seconds / flow)]
	if liquid.burn_seconds > 0.0:
		text += ", burns for %s damage per second" % _short(burn_dps)
	return text
