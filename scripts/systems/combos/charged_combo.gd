class_name ChargedCombo
extends ComboEffect
## A combo that builds up to one big event: it charges while there are enemies
## on the map, shows how far it is, and lets go once it is full and has
## something worth it. Its towers keep working. Each such combo extends this
## and overrides the hooks at the end.

## Seconds to charge from empty.
@export var charge_seconds: float = 20.0
## Enemies it waits for once it is full, and the seconds after which any one
## will do.
@export var wanted_targets: int = 3
@export var patience: float = 3.0

## How charged it is, 0 to 1.
var charge := 0.0
var _waited := 0.0


func _physics_process(delta: float) -> void:
	if get_tree().get_first_node_in_group(Enemy.GROUP) != null \
			and not formation.members().any(func(tower: Tower) -> bool: return tower.is_out()):
		charge = minf(charge + delta / charge_seconds, 1.0)
		if charge >= 1.0:
			_waited += delta
			var count := targets().size()
			if count >= wanted_targets or (count > 0 and _waited >= patience):
				charge = 0.0
				_waited = 0.0
				_let_go()
	_show_charge(delta)


func _stop() -> void:
	set_physics_process(false)


func facts() -> Array[PackedStringArray]:
	return [["Every", "%s s" % _short(charge_seconds)]]


static func _short(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")


## What the towers of `towers` do together in a second, going by their stats.
static func damage_per_second(towers: Array[Tower]) -> float:
	var total := 0.0
	for tower in towers:
		total += tower.damage / maxf(tower.fire_interval, 0.01)
	return total


## The living enemies within `cells` of `point`, seen from above, where they
## will be `after` seconds from now.
func enemies_near(point: Vector3, cells: float, fliers: bool, after: float = 0.0) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var centre := Vector2(point.x, point.z)
	var reach := cells * formation.core.cell_length
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or (enemy.flying and not fliers):
			continue
		var at := enemy.position_after(after) if after > 0.0 else enemy.global_position
		if centre.distance_to(Vector2(at.x, at.z)) <= reach:
			near.append(enemy)
	return near


## The road cell from `least` to `most` cells away that will have the most
## enemies within `cells` of it `after` seconds from now, the furthest one on a
## tie. Null if there will be nobody.
func busiest_cell(least: int, most: int, cells: float, fliers: bool, after: float) -> RoadNetwork.Cell:
	var core := formation.core
	# Work out where everyone will be once, not per cell.
	var spots: PackedVector2Array = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.is_hidden() and (fliers or not enemy.flying):
			var at := enemy.position_after(after)
			spots.append(Vector2(at.x, at.z))
	if spots.is_empty():
		return null
	var reach := cells * core.cell_length
	var best: RoadNetwork.Cell = null
	var best_count := 0
	var furthest := 0
	for cell in core.road.nodes():
		var away := HexGrid.distance(cell.hex, core.cell)
		if away < least or away > most:
			continue
		var point := core.road_cell_position(cell)
		var centre := Vector2(point.x, point.z)
		var count := 0
		for spot in spots:
			if centre.distance_to(spot) <= reach:
				count += 1
		if count > best_count or (count == best_count and count > 0 and away > furthest):
			best = cell
			best_count = count
			furthest = away
	return best


## The enemies the event would hit now.
func targets() -> Array[Enemy]:
	return []


## The big event.
func _let_go() -> void:
	pass


## Called every frame, to show how charged it is.
func _show_charge(_delta: float) -> void:
	pass
