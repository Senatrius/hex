class_name PontoonTower
extends Tower
## Pontoon: built only on water. Its harpoon hits the best enemy in its cells:
## one weak enough (see execute_rule) is dragged into the water and killed
## outright, a finisher for tanky enemies; any other takes `damage` and is
## pulled back `pull_cells` along the road.

enum ExecuteRule {
	## At or below `execute_share` of its full health.
	SHARE_OF_HEALTH,
	## At or below `execute_health`.
	FLAT_HEALTH,
}

@export var execute_rule: ExecuteRule = ExecuteRule.SHARE_OF_HEALTH
@export_range(0.05, 1.0, 0.05) var execute_share: float = 0.35
@export var execute_health: float = 10.0
## Cells a harpooned enemy that isn't killed is pulled back.
@export var pull_cells: float = 1.0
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
	if execute_rule == ExecuteRule.FLAT_HEALTH:
		return enemy.health <= execute_health
	return enemy.health <= execute_share * enemy.max_health


func _attack() -> bool:
	var targets := find_targets(shots_per_volley())
	if targets.is_empty():
		return false
	_aim_at(targets[0])
	var muzzle := global_transform * (Vector3.UP * muzzle_height)
	for i in targets.size():
		var enemy := targets[i]
		if not enemy.is_alive():
			continue
		var executed := can_execute(enemy)
		_rope(i).flash(muzzle, enemy.aim_point(), kill_color if executed else rope_color,
				rope_width * cell_length, rope_time)
		if executed:
			# Dragged under: whatever health it has left.
			enemy.take_damage(enemy.health + 1.0)
			continue
		if pull_cells > 0.0:
			if drags_cell:
				for other in _enemies_on(enemy.cell):
					if other != enemy:
						other.pull_back(pull_cells)
			enemy.pull_back(pull_cells)
		enemy.take_damage(damage)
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



func stat_summary() -> String:
	var rule := "%d%% health" % roundi(execute_share * 100.0) \
			if execute_rule == ExecuteRule.SHARE_OF_HEALTH else "%s health" % _short(execute_health)
	return "%s, drags under at %s" % [super(), rule]
