class_name SniperTower
extends Tower
## Sniper: very long reach, a slow, heavy, instant shot at one enemy. On high
## ground (the top edge of a cliff, see is_on_high_ground()) its pattern
## reaches `high_ground_reach` cells further, so cliffs overlooking the road
## are the places to put it. It goes for the strongest enemy first by default.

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


func _init() -> void:
	# Picks off the big ones, unless its scene or the player says otherwise.
	target_order = TargetOrder.Rule.STRONGEST


func _ready() -> void:
	super()
	_tracer(0)


## Whether `hex` is high ground: it has a neighbour lower than it across a
## cliff, so the tower stands at a cliff's top edge (as a Rockfall does).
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
	for i in targets.size():
		var enemy := targets[i]
		var amount := shot_damage(enemy)
		_tracer(i).flash(from, enemy.aim_point(), crit_color if last_shot_crit else tracer_color,
				tracer_width * cell_length * (2.0 if last_shot_crit else 1.0), tracer_time)
		var at := enemy.aim_point()
		enemy.take_damage(amount, damage_type)
		for mod in mods:
			mod.on_shot_landed(self, at)
	_note_shots(targets)
	return true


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
