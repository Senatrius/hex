class_name Dragon
extends ChargedCombo
## Three flamethrowers in line behind each other, facing down a straight road,
## and an oil sprayer at the back. When there's enough fire and oil, a dragon
## of flame flies out along the road, round every bend, and leaves it burning.

## The dragon (a scene with a FireDragon root).
@export var dragon_scene: PackedScene
## Road cells it flies.
@export_range(3, 30) var flight_cells: int = 12
## Seconds' worth of the three flamethrowers' damage it does to everyone it
## passes.
@export var power_seconds: float = 5.0
## What it sets alight burns this many times as hot as the sprayer's oil, for
## burn_seconds. The road burns as hot as the oil itself.
@export var burn_factor: float = 0.85
@export var burn_seconds: float = 4.0
## The burning road.
@export var fire_scene: PackedScene

@export_group("Look")
## Grows at the front flamethrower's nozzle as it charges.
@export var ember: Node3D
## Its full size, in cells.
@export var ember_cells: float = 0.22

var _flames: Array[Tower] = []
var _sprayer: SprayerTower
var _fires: CellFires


func _ready() -> void:
	_flames = formation.members_of(FlameTower)
	_sprayer = formation.member(SprayerTower) as SprayerTower
	_fires = CellFires.new(self, fire_scene)
	_show_charge(0.0)


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Damage", "%d to each" % roundi(damage_per_second(formation.members_of(FlameTower)) * power_seconds)],
		["Burns for", "%s s" % _short(burn_seconds)],
		["Flies", "%d hexes" % flight_cells],
	] as Array[PackedStringArray])
	return rows


## The road cells it would fly over: straight ahead of the towers and on from
## there, away from the camp or towards it, whichever way that is.
func flight() -> Array[RoadNetwork.Cell]:
	var road := formation.core.road
	var ahead := formation.cells.keys()
	var first := road.get_cell(ahead[0])
	var second := road.get_cell(ahead[1])
	var path: Array[RoadNetwork.Cell] = []
	if first == null or second == null:
		return path
	path.append(first)
	if second.previous == first:
		path.append_array(road.longest_way_up(second, flight_cells - 1))
	else:
		for cell in road.chain_to_camp(second):
			if cell.hex != road.camp and path.size() < flight_cells:
				path.append(cell)
	return path


func targets() -> Array[Enemy]:
	var on_way: Dictionary[Vector2i, bool] = {}
	for cell in flight():
		on_way[cell.hex] = true
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and on_way.has(enemy.cell):
			found.append(enemy)
	return found


func _let_go() -> void:
	var path := flight()
	if path.size() < 2:
		return
	var dragon := dragon_scene.instantiate() as FireDragon
	dragon.route = formation.core.road.route_along_cells(path).curve
	dragon.map_transform = formation.core.map_transform
	dragon.cell_length = formation.core.cell_length
	dragon.damage = damage_per_second(_flames) * power_seconds
	dragon.burn_dps = _sprayer.burn_dps * burn_factor
	dragon.burn_seconds = burn_seconds
	dragon.source = formation.tally
	dragon.passed.connect(_on_dragon_passed.bind(path))
	add_child(dragon)


## Sets the road on fire behind it.
func _on_dragon_passed(point: Vector3, path: Array[RoadNetwork.Cell]) -> void:
	var core := formation.core
	var hex := core.grid.world_to_axial(core.map_transform.affine_inverse() * point)
	for cell in path:
		if cell.hex == hex and not _fires.is_burning(hex):
			_fires.light(hex, core.road_cell_position(cell), core.cell_length, burn_seconds,
					_sprayer.burn_dps, formation.tally)


func _show_charge(_delta: float) -> void:
	var front := formation.core
	if not is_instance_valid(front):
		return
	ember.global_position = front.muzzle_position() \
			- front.global_basis.z.normalized() * 0.18 * front.cell_length
	var pulse := 1.0 + 0.12 * charge * sin(Time.get_ticks_msec() * lerpf(0.004, 0.02, charge))
	ember.scale = Vector3.ONE * maxf(charge * ember_cells * front.cell_length * pulse, 0.001)


func _stop() -> void:
	super()
	_fires.put_out()
