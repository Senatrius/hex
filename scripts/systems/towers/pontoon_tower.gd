class_name PontoonTower
extends Tower
## Pontoon: built only on water. Its harpoon hits the best enemy in its cells:
## one weak enough (see execute_rule) is dragged into the water and killed
## outright, a finisher for tanky enemies; any other takes `damage` and is
## pulled back `pull_cells` along the road. On a bridge, or wading, enemies are
## easier to drag under.

enum ExecuteRule {
	## At or below `execute_share` of its full health.
	SHARE_OF_HEALTH,
	## At or below `execute_health`.
	FLAT_HEALTH,
}

## The most health, as a share, anything can be dragged under from.
const MOST_SHARE := 0.9

@export var execute_rule: ExecuteRule = ExecuteRule.SHARE_OF_HEALTH
@export_range(0.05, 1.0, 0.05) var execute_share: float = 0.35
@export var execute_health: float = 10.0
## How much more health an enemy with water under it may have left (see
## Enemy.is_over_water()): this many times as much.
@export_range(1.0, 3.0, 0.05) var over_water_factor: float = 1.5
## Cells a harpooned enemy that isn't killed is pulled back.
@export var pull_cells: float = 1.5
@export var rope_color: Color = Color(0.3, 0.22, 0.14)
## Rope colour when it drags an enemy under.
@export var kill_color: Color = Color(0.75, 0.15, 0.1)
## Seconds the rope stays on screen.
@export var rope_time: float = 0.3
## Rope width, as a share of a cell.
@export var rope_width: float = 0.02

@export_group("Upgrades")
## Whether a pulled enemy drags the others on its cell back with it.
@export var drags_cell: bool = false
@export_group("")

## One rope per harpoon (the first made in _ready).
var _ropes: Array[Beam] = []


func _ready() -> void:
	super()
	_rope(0)


## Whether the harpoon would drag `enemy` under.
func can_execute(enemy: Enemy) -> bool:
	var factor := over_water_factor if enemy.is_over_water() else 1.0
	# Bosses don't fall for what buildings teach it.
	if not enemy.boss and _is_beside_water(enemy.cell):
		factor *= _beside_water_factor()
	if execute_rule == ExecuteRule.FLAT_HEALTH:
		return enemy.health <= execute_health * factor
	var learnt := 0.0 if enemy.boss else learnt_share()
	return enemy.health <= _limit(factor, learnt) * enemy.max_health


## The share of health it drags under from, where the ground makes it `factor`
## times as much.
func _limit(factor: float, learnt: float) -> float:
	return minf((execute_share + learnt) * factor, maxf(MOST_SHARE, execute_share))


## What its kills have added to execute_share (see PontoonMod).
func learnt_share() -> float:
	var learnt := 0.0
	for mod in mods:
		var pontoon_mod := mod as PontoonMod
		if pontoon_mod != null and pontoon_mod.kills_per_percent > 0:
			@warning_ignore("integer_division")
			learnt = maxf(learnt, minf(tally.kills / pontoon_mod.kills_per_percent * 0.01, pontoon_mod.most_learnt))
	return learnt


func _beside_water_factor() -> float:
	var factor := 1.0
	for mod in mods:
		if mod is PontoonMod:
			factor = maxf(factor, (mod as PontoonMod).beside_water_factor)
	return factor


func _is_beside_water(hex: Vector2i) -> bool:
	if grid == null:
		return false
	for direction in HexGrid.DIRECTIONS:
		if grid.has_hex(hex + direction) and grid.get_height(hex + direction) <= 0:
			return true
	return false


func _attack() -> bool:
	var targets := find_targets(shots_per_volley())
	if targets.is_empty():
		return false
	_aim_at(targets[0])
	var from := muzzle_position()
	for i in targets.size():
		var enemy := targets[i]
		if not enemy.is_alive():
			continue
		var executed := can_execute(enemy)
		_rope(i).flash(from, enemy.aim_point(), kill_color if executed else rope_color,
				rope_width * cell_length, rope_time)
		if executed:
			# Dragged under: whatever health it has left.
			enemy.kill(tally)
			continue
		if pull_cells > 0.0:
			if drags_cell:
				for other in _enemies_on(enemy.cell):
					if other != enemy:
						other.slide_back(pull_cells)
			enemy.slide_back(pull_cells)
		enemy.take_damage(damage, damage_type, true, tally)
	return true


## Living enemies standing on `hex`.
func _enemies_on(hex: Vector2i) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and enemy.cell == hex:
			found.append(enemy)
	return found


## Rope number `index`, made when first needed.
func _rope(index: int) -> Beam:
	while _ropes.size() <= index:
		var beam := Beam.new()
		beam.name = "Rope" if _ropes.is_empty() else "Rope%d" % (_ropes.size() + 1)
		add_child(beam)
		_ropes.append(beam)
	return _ropes[index]



func stat_rows() -> Array[PackedStringArray]:
	var rows := super()
	rows.append(["Drags under at", _limit_text(1.0)])
	rows.append(["On a bridge", _limit_text(over_water_factor)])
	if _beside_water_factor() > 1.0:
		rows.append(["Beside water", _limit_text(_beside_water_factor())])
	return rows


func _limit_text(factor: float) -> String:
	if execute_rule == ExecuteRule.FLAT_HEALTH:
		return "%s health" % _short(execute_health * factor)
	return "%d%% health" % roundi(_limit(factor, learnt_share()) * 100.0)
