class_name SniperTower
extends Tower
## Sniper: very long reach, a slow, heavy, instant shot at one enemy. On high
## ground (the top edge of a cliff, see is_on_high_ground()) its pattern
## reaches `high_ground_reach` cells further, so cliffs overlooking the road
## are the places to put it. It goes for the strongest enemy first by default.
## It also covers every LookoutPoint, however far away.

## Seconds between shots after a kill (see SniperMod.quick_shots).
const QUICK_RELOAD := 0.35
## How near the line of a shot going through others are hit, in cells.
const LINE_WIDTH := 0.4

## Extra pattern reach, in cells, on high ground.
@export_range(0, 4) var high_ground_reach: int = 2

@export_group("Tracer")
@export var tracer_color: Color = Color(1.0, 0.95, 0.75)
## The tracer of a critical hit.
@export var crit_color: Color = Color(1.0, 0.2, 0.1)
## Seconds the tracer stays on screen.
@export var tracer_time: float = 0.15
## Tracer width, as a share of a cell.
@export var tracer_width: float = 0.025

## One tracer per target of a shot (the first made in _ready).
var _tracers: Array[Beam] = []
## `pattern` with the high ground bonus (made when first needed).
var _high_pattern: TargetPattern
var _high_source: TargetPattern
## Quick shots in a row so far, and whether the next shot is one.
var _quick_shots := 0
var _is_quick := false


func _init() -> void:
	# Picks off the big ones, unless its scene or the player says otherwise.
	target_order = TargetOrder.Rule.STRONGEST


func _ready() -> void:
	super()
	_tracer(0)


## Whether `hex` is high ground: it has a neighbour lower than it across a
## cliff, so the tower stands at a cliff's top edge.
func is_on_high_ground(hex: Vector2i) -> bool:
	if grid == null or not grid.has_hex(hex):
		return false
	var level := grid.get_height(hex)
	for direction in 6:
		var below := grid.neighbour(hex, direction)
		if grid.has_hex(below) and grid.get_height(below) < level and grid.is_cliff(hex, below):
			return true
	return false


## Its pattern's cells, reaching further on high ground.
func covered_cells_at(hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	if pattern == null:
		return []
	if high_ground_reach > 0 and is_on_high_ground(hex):
		return Tower.cells_covered(_get_high_pattern(), hex, p_facing)
	return Tower.cells_covered(reach_pattern(), hex, p_facing)


## Its own reach, and what lookouts watch for it.
func target_cells() -> Array[Vector2i]:
	var cells := super()
	if is_inside_tree():
		for node in get_tree().get_nodes_in_group(LookoutPoint.GROUP):
			for hex in (node as LookoutPoint).watched_cells():
				if not cells.has(hex):
					cells.append(hex)
	return cells


func placement_hint() -> String:
	if high_ground_reach > 0:
		return "a free land hex (reaches %d further at a cliff's top)" % high_ground_reach
	return super()


func _attack() -> bool:
	var targets := find_targets(shots_per_volley())
	if targets.is_empty():
		return false
	_aim_at(targets[0])
	var from := muzzle_position()
	var goes_through := mods.any(func(mod: TowerMod) -> bool:
		return mod is SniperMod and (mod as SniperMod).goes_through)
	var kills_before := tally.kills
	for i in targets.size():
		var enemy := targets[i]
		var amount := shot_damage(enemy)
		var others: Array[Enemy] = []
		var end := enemy.aim_point()
		if goes_through:
			end = _line_end(enemy)
			others = _on_line(end, enemy)
		_tracer(i).flash(from, end, crit_color if last_shot_crit else tracer_color,
				tracer_width * cell_length * (2.0 if last_shot_crit else 1.0), tracer_time)
		var at := enemy.aim_point()
		enemy.take_damage(amount, damage_type, true, tally)
		for other in others:
			other.take_damage(amount, damage_type, true, tally)
		for mod in mods:
			mod.on_shot_landed(self, at)
	_note_shots(targets)
	_count_quick_shot(tally.kills > kills_before)
	return true


func _reload_seconds() -> float:
	return QUICK_RELOAD if _is_quick else super()


## Decides whether it may shoot again at once.
func _count_quick_shot(has_killed: bool) -> void:
	var most := 0
	for mod in mods:
		if mod is SniperMod:
			most = maxi(most, (mod as SniperMod).quick_shots)
	_is_quick = has_killed and _quick_shots < most
	_quick_shots = _quick_shots + 1 if _is_quick else 0


## Where a shot at `target` that goes through it ends: as far from the tower as
## it reaches, or at the target if that is further (a lookout's).
func _line_end(target: Enemy) -> Vector3:
	var reach := 0
	for hex in covered_cells_at(cell, facing):
		reach = maxi(reach, HexGrid.distance(hex, cell))
	var to := target.aim_point() - global_position
	var away := Vector2(to.x, to.z).length()
	if away < 0.01:
		return target.aim_point()
	return global_position + to * maxf((reach + 0.5) * cell_length / away, 1.0)


## Everyone but `target` on the line from the tower to `end`, seen from above.
func _on_line(end: Vector3, target: Enemy) -> Array[Enemy]:
	var hit: Array[Enemy] = []
	var from := Vector2(global_position.x, global_position.z)
	var to := Vector2(end.x, end.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or enemy == target or not enemy.is_alive() or enemy.is_hidden():
			continue
		var at := Vector2(enemy.global_position.x, enemy.global_position.z)
		if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) <= LINE_WIDTH * cell_length:
			hit.append(enemy)
	return hit

func _get_high_pattern() -> TargetPattern:
	var source := reach_pattern()
	if _high_source != source or _high_pattern.reach != source.reach + high_ground_reach:
		_high_source = source
		_high_pattern = source.duplicate() as TargetPattern
		_high_pattern.reach = source.reach + high_ground_reach
	return _high_pattern


## Tracer number `index`, made when first needed.
func _tracer(index: int) -> Beam:
	while _tracers.size() <= index:
		var beam := Beam.new()
		beam.name = "Tracer" if _tracers.is_empty() else "Tracer%d" % (_tracers.size() + 1)
		add_child(beam)
		_tracers.append(beam)
	return _tracers[index]
