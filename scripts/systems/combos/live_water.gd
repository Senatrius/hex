class_name LiveWater
extends JoinedCombo

const FLICKER := 0.09

## Hexes the current runs through the water from the pontoon. The pontoon's
## extra reach comes on top.
@export var spread: int = 4
## What the lightning tower's damage is multiplied by.
@export var damage_factor: float = 1.5
## Bolts more that leap out of the water at once.
@export var more_bolts: int = 2
@export_group("Look")
@export var spark_color: Color = Color(0.7, 0.95, 1.0)
@export_range(0, 40) var sparks: int = 18

var _water: Array[Vector2i] = []
var _drag_wait := 0.0
var _flicker := 0.0
var _sparks: MeshInstance3D
var _shape := RandomNumberGenerator.new()


func _ready() -> void:
	super()
	_sparks = LightningMesh.make_node(spark_color)
	add_child(_sparks)
	(weapon as ChainTower).bolts_from = _nearest_water
	weapon.struck.connect(_on_struck)


func changes() -> Array[StatChange]:
	return [
		change(&"damage", StatChange.Op.MULTIPLY, damage_factor),
		change(&"chains", StatChange.Op.ADD, more_bolts),
	]


func facts() -> Array[PackedStringArray]:
	return [
		["Damage", percent(damage_factor)],
		["Runs through", "%d hexes of water" % _reached_water().size()],
		["Bolts at once", str((weapon as ChainTower).chains + (0 if is_inside_tree() else more_bolts))],
		["Drags under", "whoever is weak enough"],
	]


func _change_weapon() -> void:
	super()
	_water = _reached_water()
	weapon.lend_cells(_shore)


func _reached_water() -> Array[Vector2i]:
	var reached := helper.hexes()
	var edge: Array[Vector2i] = reached.duplicate()
	for step in spread + helper.extra_reach:
		var next: Array[Vector2i] = []
		for hex in edge:
			for direction in HexGrid.DIRECTIONS:
				var beside := hex + direction
				if weapon.grid.has_hex(beside) and weapon.grid.get_height(beside) == 0 \
						and not reached.has(beside):
					reached.append(beside)
					next.append(beside)
		edge = next
	return reached


func _shore() -> Array[Vector2i]:
	var cells: Dictionary[Vector2i, bool] = {}
	for hex in _water:
		cells[hex] = true
		for direction in HexGrid.DIRECTIONS:
			cells[hex + direction] = true
	return cells.keys()


func _nearest_water(enemy: Enemy) -> Vector3:
	var best := helper.global_position
	for hex in _water:
		var at := weapon.cell_position(hex, true)
		if at.distance_squared_to(enemy.global_position) < best.distance_squared_to(enemy.global_position):
			best = at
	return best


func _on_struck(enemy: Enemy) -> void:
	var pontoon := helper as PontoonTower
	if _drag_wait > 0.0 or enemy.flying or not enemy.is_alive() \
			or not weapon.target_cells().has(enemy.cell) or not pontoon.can_execute(enemy):
		return
	_drag_wait = pontoon.fire_interval / pontoon.shots_per_volley()
	enemy.kill(pontoon.tally)


func _physics_process(delta: float) -> void:
	_drag_wait -= delta
	_flicker -= delta
	if _flicker > 0.0:
		return
	_flicker = FLICKER
	var paths: Array = []
	for i in sparks:
		var hex: Vector2i = _water[_shape.randi_range(0, _water.size() - 1)]
		var at := weapon.cell_position(hex, true) + _aside(0.4)
		paths.append([at, at + _aside(0.35)] as Array[Vector3])
	paths.append([weapon.muzzle_position(), helper.muzzle_position()] as Array[Vector3])
	_sparks.mesh = LightningMesh.build(paths, 0.03 * weapon.cell_length, get_viewport().get_camera_3d(),
			_shape, 3, 0.15)
	_sparks.global_transform = Transform3D.IDENTITY


func _aside(most: float) -> Vector3:
	return Vector3(_shape.randf_range(-most, most), 0.02, _shape.randf_range(-most, most)) * weapon.cell_length


func _release(lightning: Tower) -> void:
	if lightning.struck.is_connected(_on_struck):
		lightning.struck.disconnect(_on_struck)
		(lightning as ChainTower).bolts_from = Callable()
		lightning.lend_cells(Callable())
