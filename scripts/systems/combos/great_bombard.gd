class_name GreatBombard
extends ChargedCombo
## A roller with three cannons behind it in a diamond: together they load a
## huge boulder and shoot it far up the road, where most enemies are. It
## leaves a crater, then rolls back down the road through everyone else.

## The boulder in the air (a scene with a GreatBoulder root) and on the road
## (one with a RollingBoulder root).
@export var shot_scene: PackedScene
@export var rolling_scene: PackedScene
## Where the boulder lands: this many cells away at least and at most.
@export var least_cells: int = 3
@export var most_cells: int = 9
## Seconds' worth of all four towers' damage where it lands, and to everyone it
## rolls over.
@export var landing_seconds: float = 11.0
@export var rolling_seconds: float = 5.0
@export var blast_cells: float = 1.2
## Cells those in the blast are knocked back.
@export var knock_cells: float = 0.8
## Road cells it rolls back, and its size then, in cells.
@export_range(1, 30) var roll_cells: int = 8
@export var boulder_cells: float = 0.42

@export_group("Look")
## The boulder being loaded, over the middle of the diamond.
@export var loaded: Node3D
@export var loaded_height: float = 0.75
## Puffs at the cannons as it goes.
@export var puff_scene: PackedScene

var _towers: Array[Tower] = []
var _middle := Vector3.ZERO


func _ready() -> void:
	_towers = formation.members()
	for tower in _towers:
		_middle += tower.global_position / _towers.size()
	loaded.global_position = _middle + Vector3.UP * loaded_height * formation.core.cell_length
	_show_charge(0.0)


func targets() -> Array[Enemy]:
	return _enemies_near(_point(best_spot())) if best_spot() != null else ([] as Array[Enemy])


## The road cell in reach with the most enemies round it, the furthest one on
## a tie, or null if there's nobody.
func best_spot() -> RoadNetwork.Cell:
	var best: RoadNetwork.Cell = null
	var most := 0
	var furthest := 0
	for cell in formation.core.road.nodes():
		var away := HexGrid.distance(cell.hex, formation.core.cell)
		if away < least_cells or away > most_cells:
			continue
		var count := _enemies_near(_point(cell)).size()
		if count > most or (count == most and count > 0 and away > furthest):
			best = cell
			most = count
			furthest = away
	return best


func _point(cell: RoadNetwork.Cell) -> Vector3:
	return formation.core.road_cell_position(cell)


## Everyone on the ground a boulder landing at `point` hits.
func _enemies_near(point: Vector3) -> Array[Enemy]:
	var near: Array[Enemy] = []
	var centre := Vector2(point.x, point.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.flying and centre.distance_to(Vector2(
				enemy.global_position.x, enemy.global_position.z)) <= blast_cells * formation.core.cell_length:
			near.append(enemy)
	return near


func _let_go() -> void:
	var spot := best_spot()
	if spot == null:
		return
	var length := formation.core.cell_length
	var shot := shot_scene.instantiate() as GreatBoulder
	shot.from = loaded.global_position
	shot.to = _point(spot)
	shot.cell_length = length
	shot.radius_cells = boulder_cells
	shot.blast_cells = blast_cells
	shot.landed.connect(_on_landed.bind(spot))
	add_child(shot)
	for tower in _towers:
		if tower != formation.core and puff_scene != null:
			var puff := puff_scene.instantiate() as Node3D
			if "radius" in puff:
				puff.radius = 0.35 * length
			add_child(puff)
			puff.global_position = tower.muzzle_position()


func _on_landed(point: Vector3, spot: RoadNetwork.Cell) -> void:
	var power := damage_per_second(_towers)
	for enemy in _enemies_near(point):
		enemy.knock_back(knock_cells)
		enemy.take_damage(power * landing_seconds, Damage.Type.CRUSH)
	# And back down the road.
	var core := formation.core
	var path: Array[RoadNetwork.Cell] = []
	for cell in core.road.chain_to_camp(spot):
		if cell.hex != core.road.camp and path.size() < roll_cells:
			path.append(cell)
	if path.size() < 2:
		return
	var boulder := rolling_scene.instantiate() as RollingBoulder
	boulder.route = core.road.route_along_cells(path).curve
	boulder.map_transform = core.map_transform
	boulder.cell_length = core.cell_length
	boulder.radius_cells = boulder_cells
	boulder.speed = 3.5
	boulder.damage = power * rolling_seconds
	boulder.stagger_seconds = 0.5
	add_child(boulder)


func _show_charge(delta: float) -> void:
	loaded.scale = Vector3.ONE * maxf(charge * boulder_cells * formation.core.cell_length, 0.001)
	loaded.rotate_y(delta * 0.6)
