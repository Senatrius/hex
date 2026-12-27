class_name SeaOfFire
extends ChargedCombo
## A pontoon, a flamethrower and an oil sprayer, all touching at the shore. Oil
## creeps out over the water as it charges, further and further, until all of it
## goes up at once from the pontoon outwards, bridges over it and roads along
## it included.

## Cells the oil spreads from the pontoon, over water it can flow to.
@export_range(1, 8) var spread_cells: int = 4
## Seconds' worth of the flamethrower's damage everyone in it takes as it goes
## up.
@export var power_seconds: float = 14.0
## Then it burns this long, this many times as hot as the sprayer's oil.
@export var burn_seconds: float = 5.0
@export var burn_factor: float = 0.6
## Seconds the fire takes from one ring of cells to the next.
@export var ring_seconds: float = 0.13
## The burning water, one per cell (a GroundFire scene).
@export var fire_scene: PackedScene

@export_group("Look")
@export var oil_color: Color = Color(0.05, 0.045, 0.04, 0.8)

## The water cells the oil can reach, ring by ring from the pontoon.
var rings: Array[Array] = []

var _flame: FlameTower
var _sprayer: SprayerTower
var _core: Tower
var _fires: CellFires
var _oil: MultiMeshInstance3D
## The ring that goes up next, or -1.
var _next_ring := -1
var _ring_wait := 0.0
var _burnt: Dictionary[int, bool] = {}


func _ready() -> void:
	_core = formation.core
	_flame = formation.member(FlameTower) as FlameTower
	_sprayer = formation.member(SprayerTower) as SprayerTower
	_fires = CellFires.new(self, fire_scene)
	_find_rings()
	_lay_oil()
	_show_charge(0.0)


func _physics_process(delta: float) -> void:
	super(delta)
	if _fires.any():
		# No new oil before this has burnt off.
		charge = 0.0
	if _next_ring >= 0:
		_ring_wait -= delta
		while _next_ring >= 0 and _ring_wait <= 0.0:
			_ring_wait += ring_seconds
			_light(_next_ring)
			_next_ring = _next_ring + 1 if _next_ring + 1 < rings.size() else -1


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Damage", "%d to each" % roundi(damage_per_second([formation.member(FlameTower)] as Array[Tower]) * power_seconds)],
		["Burns for", "%s s" % _short(burn_seconds)],
		["Spreads", "%d hexes" % spread_cells],
	] as Array[PackedStringArray])
	return rows


## Everyone on the oil or on road next to it.
func targets() -> Array[Enemy]:
	var found: Array[Enemy] = []
	for ring in rings:
		found.append_array(_enemies_by(ring, found))
	return found


func _let_go() -> void:
	_burnt.clear()
	_next_ring = 0
	_ring_wait = 0.0


## Sets ring number `index` on fire.
func _light(index: int) -> void:
	var up := _core.map_transform.basis.y.normalized() * 0.02 * _core.grid.hex_size
	for hex: Vector2i in rings[index]:
		# Up to the deck of a bridge over it, so it burns whoever is crossing.
		var deck := _core.road.get_deck(hex) if _core.road != null else null
		var at := _core.road_cell_position(deck) if deck != null else _core.cell_position(hex, true)
		_fires.light(hex, at + up, _core.cell_length, burn_seconds, _sprayer.burn_dps * burn_factor,
				formation.tally)
	var hurt := damage_per_second([_flame] as Array[Tower]) * power_seconds
	for enemy in _enemies_by(rings[index], []):
		if _burnt.has(enemy.get_instance_id()):
			continue
		_burnt[enemy.get_instance_id()] = true
		enemy.ignite(_sprayer.burn_dps * burn_factor, burn_seconds, true, formation.tally)
		enemy.take_damage(hurt, Damage.Type.FIRE, false, formation.tally)


## Enemies on the ground on `hexes` or a cell next to one, but `known`.
func _enemies_by(hexes: Array, known: Array[Enemy]) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying or known.has(enemy):
			continue
		if hexes.any(func(hex: Vector2i) -> bool: return HexGrid.distance(hex, enemy.cell) <= 1):
			found.append(enemy)
	return found


## Follows the water out from the pontoon.
func _find_rings() -> void:
	var grid := _core.grid
	var seen: Dictionary[Vector2i, bool] = {_core.cell: true}
	rings = [[_core.cell]]
	for step in spread_cells:
		var next: Array = []
		for hex: Vector2i in rings[-1]:
			for direction in HexGrid.DIRECTIONS:
				var other: Vector2i = hex + direction
				if not seen.has(other) and grid.has_hex(other) and grid.get_height(other) == 0:
					seen[other] = true
					next.append(other)
		if next.is_empty():
			break
		rings.append(next)


## A dark, shiny patch on every oily cell, in the order the oil gets there.
func _lay_oil() -> void:
	var size := _core.grid.hex_size
	var patch := CylinderMesh.new()
	patch.top_radius = size
	patch.bottom_radius = size
	patch.height = 0.01 * size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = oil_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.08
	material.metallic = 0.4
	patch.material = material
	var hexes: Array[Vector2i] = []
	for ring in rings:
		hexes.append_array(ring)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = hexes.size()
	var up := _core.map_transform.basis.y.normalized()
	# A cylinder's first corner is along Z, a hex's along X.
	var turn := _core.map_transform.basis * Basis(Vector3.UP, PI / 6.0)
	for i in hexes.size():
		# Bridge decks sit 0.08 hex above the water; the oil just above the water.
		multimesh.set_instance_transform(i, Transform3D(turn, _core.cell_position(hexes[i], true) - up * 0.06 * size))
	_oil = MultiMeshInstance3D.new()
	_oil.top_level = true
	_oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_oil.multimesh = multimesh
	add_child(_oil)
	_oil.global_transform = Transform3D.IDENTITY


func _show_charge(_delta: float) -> void:
	# While it burns, all of it is still there.
	var share := 1.0 if _next_ring >= 0 or _fires.any() else charge
	_oil.multimesh.visible_instance_count = ceili(share * _oil.multimesh.instance_count)


func _stop() -> void:
	super()
	_fires.put_out()
	_oil.visible = false
