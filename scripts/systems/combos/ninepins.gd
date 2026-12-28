class_name Ninepins
extends ChargedCombo
## A roller and a net thrower at the two ends of a straight of five road cells.
## Nets drop over the whole straight at once and pin everyone down, then an
## oversized boulder comes through from the roller's end.

## The net that falls (a NetDrape scene) and the boulder (a RollingBoulder
## scene).
@export var net_scene: PackedScene
@export var boulder_scene: PackedScene
## Seconds everyone is pinned, and fliers stay down.
@export var hold_seconds: float = 2.2
@export var grounded_seconds: float = 4.0
## Seconds after the nets that the boulder starts.
@export var boulder_delay: float = 0.5
## Seconds' worth of both towers' damage the boulder does.
@export var power_seconds: float = 30.0
@export var boulder_cells: float = 0.5
@export var boulder_speed: float = 4.5

@export_group("Look")
@export var net_cells: float = 0.95
## Height nets fall from, in cells, and the seconds it takes.
@export var fall_cells: float = 1.6
@export var fall_seconds: float = 0.3
## The boulder waiting over the roller and the net over its thrower, growing as
## it charges.
@export var loaded: Node3D
@export var bundle: Node3D
@export var loaded_height: float = 0.7

var _roller: RollerTower
var _net: NetTower
## The straight, from the roller's end.
var _lane: Array[Vector2i] = []
var _boulder_in := -1.0
## Those pinned this time (instance ids), for the strike.
var _pinned: Array[int] = []


func _ready() -> void:
	_roller = formation.member(RollerTower) as RollerTower
	_net = formation.member(NetTower) as NetTower
	_lane.assign(formation.cells.keys())
	var up := Vector3.UP * loaded_height * _roller.cell_length
	loaded.global_position = _roller.global_position + up
	bundle.global_position = _net.global_position + up * 1.2
	_show_charge(0.0)


func _physics_process(delta: float) -> void:
	super(delta)
	if _boulder_in >= 0.0:
		_boulder_in -= delta
		if _boulder_in < 0.0:
			_roll()


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Holds for", "%s s" % _short(hold_seconds)],
		["Damage", "%d to each" % roundi(damage_per_second(formation.members()) * power_seconds)],
	] as Array[PackedStringArray])
	return rows


func targets() -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and _lane.has(enemy.cell):
			found.append(enemy)
	return found


func _let_go() -> void:
	for i in range(0, _lane.size(), 2):
		_drop_net(_point(_lane[i]))
	_pinned.clear()
	for enemy in targets():
		if enemy.cuts_nets:
			continue
		enemy.bring_down(grounded_seconds)
		enemy.slow(0.0, hold_seconds)
		_pinned.append(enemy.get_instance_id())
	_boulder_in = boulder_delay


func _point(hex: Vector2i) -> Vector3:
	return _roller.road_cell_position(_roller.road.get_cell(hex))


func _drop_net(at: Vector3) -> void:
	var net := net_scene.instantiate() as NetDrape
	net.radius = net_cells * _roller.cell_length
	net.lie_seconds = hold_seconds
	add_child(net)
	net.global_position = at + Vector3.UP * fall_cells * _roller.cell_length
	net.create_tween().tween_property(net, "global_position", at, fall_seconds) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _roll() -> void:
	var road := _roller.road
	var path: Array[RoadNetwork.Cell] = []
	for hex in _lane:
		path.append(road.get_cell(hex))
	var boulder := boulder_scene.instantiate() as RollingBoulder
	boulder.route = road.route_along_cells(path).curve
	boulder.map_transform = _roller.map_transform
	boulder.cell_length = _roller.cell_length
	boulder.level_height = _roller.grid.height_step
	boulder.radius_cells = boulder_cells
	boulder.speed = boulder_speed
	boulder.damage = damage_per_second(formation.members()) * power_seconds
	boulder.stagger_seconds = 0.4
	boulder.gain_per_enemy = _roller.boulder_gain()
	boulder.source = formation.tally
	boulder.tree_exiting.connect(_call_it)
	add_child(boulder)


## Nobody left standing out of three or more: a strike.
func _call_it() -> void:
	if not is_inside_tree() or _pinned.size() < 3:
		return
	for id in _pinned:
		var enemy := instance_from_id(id) as Enemy
		if enemy != null and enemy.is_alive():
			return
	FloatingText.pop.call_deferred(self, "Strike!",
			_point(_lane[2]) + Vector3.UP * 0.6 * _roller.cell_length,
			Color(1.0, 0.85, 0.3), _roller.grid.hex_size, 1.8)


func _show_charge(delta: float) -> void:
	# The boulder stays until it rolls.
	var share := 1.0 if _boulder_in >= 0.0 else charge
	loaded.scale = Vector3.ONE * maxf(share * boulder_cells * _roller.cell_length, 0.001)
	loaded.rotate_y(delta * 0.6)
	bundle.scale = Vector3.ONE * maxf(charge * 0.35 * _roller.cell_length, 0.001)
