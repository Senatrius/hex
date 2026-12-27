class_name ArrowRain
extends ChargedCombo
## Five arrow towers, two rows deep beside the road: every so often they all
## shoot straight up, and a stretch of road goes dark under the arrows coming
## down where most enemies will be. Fliers are hit too.

## The arrows in the air (a scene with an ArrowStorm root).
@export var storm_scene: PackedScene
## Where it falls: this many cells away at least and at most.
@export var least_cells: int = 1
@export var most_cells: int = 7
@export var radius_cells: float = 1.7
## Seconds' worth of the five towers' damage everyone under it takes.
@export var power_seconds: float = 6.0
## Hits that comes in.
@export_range(1, 20) var hits: int = 5
## Seconds an arrow is in the air, and from the first landing to the last.
@export var flight_seconds: float = 1.7
@export var rain_seconds: float = 1.5

@export_group("Look")
## A bundle of arrows over the towers, growing as it charges.
@export var bundle: Node3D
@export var bundle_cells: float = 0.5
@export var bundle_height: float = 0.95

var _towers: Array[Tower] = []


func _ready() -> void:
	_towers = formation.members()
	bundle.global_position = formation.middle() + Vector3.UP * bundle_height * formation.core.cell_length
	_show_charge(0.0)


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Damage", "%d to each" % roundi(damage_per_second(formation.members()) * power_seconds)],
		["Falls on", "%s hexes wide" % _short(radius_cells * 2.0)],
		["Reach", "%d hexes" % most_cells],
	] as Array[PackedStringArray])
	return rows


## The road cell to aim at: where most enemies will be half way through.
func best_spot() -> RoadNetwork.Cell:
	return busiest_cell(least_cells, most_cells, radius_cells * 0.8, true, _lead())


func targets() -> Array[Enemy]:
	var spot := best_spot()
	if spot == null:
		return []
	return enemies_near(formation.core.road_cell_position(spot), radius_cells, true, _lead())


func _lead() -> float:
	return flight_seconds + rain_seconds * 0.4


func _let_go() -> void:
	var spot := best_spot()
	if spot == null:
		return
	var storm := storm_scene.instantiate() as ArrowStorm
	for tower in _towers:
		storm.from.append(tower.muzzle_position())
	storm.to = formation.core.road_cell_position(spot)
	storm.cell_length = formation.core.cell_length
	storm.radius_cells = radius_cells
	storm.flight_seconds = flight_seconds
	storm.rain_seconds = rain_seconds
	storm.hits = hits
	storm.hit.connect(_on_hit.bind(damage_per_second(_towers) * power_seconds / hits))
	add_child(storm)


func _on_hit(point: Vector3, amount: float) -> void:
	for enemy in enemies_near(point, radius_cells, true):
		enemy.take_damage(amount, Damage.Type.PIERCE, true, formation.tally)


func _show_charge(delta: float) -> void:
	bundle.scale = Vector3.ONE * maxf(charge * bundle_cells * formation.core.cell_length, 0.001)
	bundle.rotate_y(delta * lerpf(0.3, 2.0, charge))
