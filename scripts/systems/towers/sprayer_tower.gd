class_name SprayerTower
extends Tower

@export var liquid: Liquid
## How much of a full cover one burst puts on an ordinary enemy. Big ones get
## less of it.
@export var flow: float = 1.0
## Seconds until its liquid has worn off.
@export var wear_seconds: float = 6.0
## Damage per second of its liquid: of oil once it burns, of acid on whoever
## it covers.
@export var burn_dps: float = 6.0
## It bursts at once for this many enemies that aren't covered yet...
@export_range(1, 20) var worth_bursting: int = 4
## ...and after this many seconds for fewer.
@export_range(0.0, 5.0, 0.1) var gather_seconds: float = 0.8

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
## What enemies burning in its liquid take from everything (1 = normal).
@export var smoke_exposure: float = 1.0
## Seconds' worth of burning everyone within a cell takes at once when an
## enemy covered in its liquid catches fire.
@export var flash_seconds: float = 0.0
## Share of its full health a stopped enemy killed does to those within a
## cell.
@export var shatter_share: float = 0.0
## Share of a full cover that jumps to those within a cell of an enemy it
## stops.
@export var snap_share: float = 0.0
## What enemies it has covered take from everything (1 = normal), while they
## are stopped or until it has worn off.
@export var cover_exposure: float = 1.0
## Enemies with this share of their health or less die as it covers them (not
## bosses).
@export_range(0.0, 1.0, 0.05) var finish_share: float = 0.0
## The burning ground.
@export var fire_scene: PackedScene = preload("res://scenes/ground_fire.tscn")

@export_group("Look")
## The jets, all turning together. Their speed is set so drops come down in
## its cells.
@export var jets: Array[CPUParticles3D] = []
## Turns per second.
@export var spin: float = 0.6
## Seconds a burst is seen.
@export var burst_seconds: float = 0.7
## Drop size, in cells (the particle mesh should be 1 unit across).
@export var drop_cells: float = 0.016
## Puddle radius, as a share of a hex's size, and how solid puddles look.
@export_range(0.3, 1.0, 0.05) var puddle_size: float = 0.8
@export_range(0.0, 1.0, 0.05) var puddle_opacity: float = 0.22
@export_group("")

const NEAR_CELLS := 1.0
const TEND_INTERVAL := 0.1
const DRY := 0.5
const DRIPPING := 0.4

var _spray := Spray.new()
var _spray_left := 0.0
var _puddles: MultiMeshInstance3D
var _puddles_shown: Array = []
var _trail_puddles: MultiMeshInstance3D
var _trail_reach: Dictionary[Vector2i, bool] = {}
var _trail: Dictionary[Vector2i, float] = {}
var _tend_wait := 0.0
var _gathered := 0.0
var _fires: CellFires
var _sharing := false


func _init() -> void:
	damage_type = Damage.Type.NONE
	hits_fliers = false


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


func _physics_process(delta: float) -> void:
	super(delta)
	_spray_left = maxf(_spray_left - delta, 0.0)
	for jet in jets:
		jet.emitting = _spray_left > 0.0 and not dormant
		if jet.emitting:
			jet.rotate_y(TAU * spin * delta)
	if dormant or (trail_cells <= 0 and puddle_fire_seconds <= 0.0):
		return
	_tend_wait -= delta
	if _tend_wait <= 0.0:
		_tend_wait += TEND_INTERVAL
		if trail_cells > 0:
			_update_trail()
		if puddle_fire_seconds > 0.0:
			for enemy in enemies_in_range():
				if enemy.is_burning():
					_burn_puddle(enemy)


func _attack() -> bool:
	var under := enemies_in_range()
	var dry := under.filter(_is_dry).size()
	_gathered = _gathered + get_physics_process_delta_time() if dry > 0 else 0.0
	if dry == 0 or (dry < worth_bursting and _gathered < gather_seconds):
		return false
	_gathered = 0.0
	_update_spray()
	for enemy in under:
		if enemy.is_alive():
			_coat(enemy, flow)
	_spray_left = burst_seconds
	return true


func _is_dry(enemy: Enemy) -> bool:
	var coating := enemy.coating
	return coating == null or (coating.can_take(liquid)
			and (coating.liquid != liquid or coating.amount < DRY))


func douse(enemy: Enemy, share: float = 1.0) -> void:
	_update_spray()
	_coat(enemy, share)


func _update_spray() -> void:
	_spray.liquid = liquid
	_spray.flow = flow
	_spray.wear_seconds = wear_seconds
	_spray.burn_dps = burn_dps
	_spray.source = tally
	_spray.stop_extra = stop_extra


func _coat(enemy: Enemy, share: float) -> void:
	if (flash_seconds > 0.0 or smoke_exposure > 1.0) and not enemy.caught_fire.is_connected(_on_caught_fire):
		enemy.caught_fire.connect(_on_caught_fire)
	if enemy.coat(_spray, share):
		_on_covered(enemy)


func _on_covered(enemy: Enemy) -> void:
	if slip_cells > 0.0:
		enemy.pull_back(slip_cells)
		enemy.slow(0.0, slip_seconds)
	if finish_share > 0.0 and not enemy.boss and enemy.health <= enemy.max_health * finish_share:
		_shatter(enemy)
		enemy.take_damage(enemy.max_health * 100.0, Damage.Type.NONE, false, tally, false)
		return
	var stopped := enemy.coating.stop_left()
	if cover_exposure > 1.0:
		enemy.expose(cover_exposure, stopped if stopped > 0.0 else wear_seconds)
	if stopped <= 0.0:
		return
	enemy.bring_down(maxf(grounded_seconds, stopped))
	if shared_damage > 0.0 and not enemy.hurt.is_connected(_on_stopped_hurt):
		enemy.hurt.connect(_on_stopped_hurt)
	if shatter_share > 0.0 and not enemy.died.is_connected(_on_covered_died):
		enemy.died.connect(_on_covered_died)
	if tear_share > 0.0:
		get_tree().create_timer(stopped, false, true).timeout.connect(_tear.bind(enemy.get_instance_id()))
	if snap_share > 0.0:
		for other in _near(enemy):
			_coat(other, snap_share)


func _near(enemy: Enemy) -> Array[Enemy]:
	return Enemy.near(enemy.global_position, NEAR_CELLS * cell_length).filter(func(other: Enemy) -> bool:
		return other != enemy and (hits_fliers or not other.flying))


func _has_stopped(enemy: Enemy) -> bool:
	return enemy.coating != null and enemy.coating.spray == _spray and enemy.coating.is_stopping()


func _on_stopped_hurt(enemy: Enemy, amount: float, _type: Damage.Type) -> void:
	if _sharing or not _has_stopped(enemy):
		return
	_sharing = true
	for other in _near(enemy):
		if other.is_alive() and _has_stopped(other):
			other.take_damage(amount * shared_damage, Damage.Type.NONE, false, tally, false)
	_sharing = false


func _on_covered_died(enemy: Enemy) -> void:
	if _has_stopped(enemy):
		_shatter(enemy)


func _shatter(enemy: Enemy) -> void:
	if shatter_share <= 0.0:
		return
	for other in _near(enemy):
		if other.is_alive():
			other.take_damage(enemy.max_health * shatter_share, Damage.Type.CRUSH, true, tally, false)


func _on_caught_fire(enemy: Enemy) -> void:
	if enemy.coating == null or enemy.coating.spray != _spray:
		return
	enemy.expose(smoke_exposure, liquid.burn_seconds)
	if flash_seconds <= 0.0:
		return
	var burst := burn_dps * flash_seconds
	for other in _near(enemy):
		if other.is_alive() and not other.is_burning():
			other.take_damage(burst, Damage.Type.FIRE, false, tally)
	enemy.take_damage(burst, Damage.Type.FIRE, false, tally)


func _tear(id: int) -> void:
	var enemy := instance_from_id(id) as Enemy
	if enemy != null and enemy.is_alive():
		var share := tear_share * (0.2 if enemy.boss else 1.0)
		enemy.take_damage(enemy.max_health * share, Damage.Type.NONE, false, tally, false)


func _burn_puddle(enemy: Enemy) -> void:
	if road == null or enemy.flying:
		return
	var spot := road.get_deck(enemy.cell) if enemy.on_deck() else road.get_cell(enemy.cell)
	if spot == null:
		return
	if _fires == null:
		_fires = CellFires.new(self, fire_scene)
	_fires.light(enemy.cell, road_cell_position(spot), cell_length, puddle_fire_seconds, burn_dps, tally)


func _update_trail() -> void:
	var before := _trail.keys()
	for hex: Vector2i in before:
		_trail[hex] -= TEND_INTERVAL
		if _trail[hex] <= 0.0:
			_trail.erase(hex)
	for enemy in Enemy.all():
		if enemy.flying or not _trail_reach.has(enemy.cell):
			continue
		if _trail.has(enemy.cell):
			_coat(enemy, _spray.share_in(TEND_INTERVAL) * trail_flow)
		elif enemy.coating != null and enemy.coating.spray == _spray and enemy.coating.amount >= DRIPPING:
			_trail[enemy.cell] = trail_seconds
	if _trail.keys() != before:
		var hexes: Array[Vector2i] = []
		hexes.assign(_trail.keys())
		_trail_puddles = _draw_puddles(_trail_puddles, hexes)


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


func _update_look() -> void:
	if liquid == null or grid == null:
		return
	var reach := reach_pattern().reach + 0.35
	for jet in jets:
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
	var puddles := [target_cells(), liquid]
	if _puddles == null or puddles != _puddles_shown:
		_puddles_shown = puddles
		_puddles = _draw_puddles(_puddles, target_cells())
	_update_trail_reach()


func _draw_puddles(old: MultiMeshInstance3D, hexes: Array[Vector2i]) -> MultiMeshInstance3D:
	if old != null:
		old.free()
	if puddle_opacity <= 0.0 or hexes.is_empty():
		return null
	var puddles := Puddles.build(grid, map_transform, hexes,
			Color(liquid.color, puddle_opacity), puddle_size)
	add_child(puddles)
	puddles.global_transform = Transform3D.IDENTITY
	return puddles


func stat_rows() -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = [
		["Bursts", "every %s s" % _short(fire_interval)],
		["Wears off in", "%s s" % _short(wear_seconds)],
	]
	if liquid.burn_seconds > 0.0:
		rows.append(["Burns for", "%s per second" % _short(burn_dps)])
	if liquid.corrosion > 0.0:
		rows.append(["Eats up to", "%s per second" % _short(burn_dps * liquid.corrosion)])
	return rows


func stat_note() -> String:
	return "%s: %s" % [liquid.display_name, liquid.summary()]
