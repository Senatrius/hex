class_name SniperTower
extends Tower
## Sniper: very long reach, a slow, heavy, instant shot at one enemy. On high
## ground (the top edge of a cliff, see is_on_high_ground()) its pattern
## reaches `high_ground_reach` cells further, so cliffs overlooking the road
## are the places to put it. It picks the toughest enemy in reach by default.

enum TargetRule {
	## The one with the most health left: picks off the big ones.
	STRONGEST,
	## The one furthest along the road, like other towers.
	FURTHEST_ALONG,
}

@export var target_rule: TargetRule = TargetRule.STRONGEST
## Extra pattern reach, in cells, on high ground.
@export_range(0, 4) var high_ground_reach: int = 2

@export_group("Tracer")
@export var tracer_color: Color = Color(1.0, 0.95, 0.75)
## Seconds the tracer stays on screen.
@export var tracer_time: float = 0.15
## Tracer width, as a share of a cell.
@export var tracer_width: float = 0.025

var _tracer: Beam
## `pattern` with the high ground bonus (made when first needed).
var _high_pattern: TargetPattern
var _high_source: TargetPattern


func _ready() -> void:
	super()
	_tracer = Beam.new()
	_tracer.name = "Tracer"
	add_child(_tracer)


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
	return Tower.cells_covered(pattern, hex, p_facing)


func placement_hint() -> String:
	if high_ground_reach > 0:
		return "a free land hex (reaches %d further at a cliff's top)" % high_ground_reach
	return super()


## The enemy it would shoot now, or null.
func pick_target() -> Enemy:
	var best: Enemy = null
	for enemy in enemies_in_range():
		if best == null or _better(enemy, best):
			best = enemy
	return best


func _attack() -> bool:
	var enemy := pick_target()
	if enemy == null:
		return false
	_aim_at(enemy)
	_tracer.flash(global_transform * (Vector3.UP * muzzle_height), enemy.aim_point(),
			tracer_color, tracer_width * cell_length, tracer_time)
	enemy.take_damage(damage)
	return true


func _better(a: Enemy, b: Enemy) -> bool:
	if target_rule == TargetRule.STRONGEST and not is_equal_approx(a.health, b.health):
		return a.health > b.health
	return a.remaining_distance() < b.remaining_distance()


func _get_high_pattern() -> TargetPattern:
	if _high_source != pattern or _high_pattern.reach != pattern.reach + high_ground_reach:
		_high_source = pattern
		_high_pattern = pattern.duplicate() as TargetPattern
		_high_pattern.reach = pattern.reach + high_ground_reach
	return _high_pattern
