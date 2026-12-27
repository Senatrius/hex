class_name StormCrown
extends ChargedCombo
## Three lightning towers round a road cell, two apart from each other (so the
## road has to bend between them): arcs join them into a cage. A storm cloud
## grows over it, faster with every enemy that walks in, until lightning comes
## down on everyone inside.

## Charge each enemy walking in adds.
@export var charge_per_enemy: float = 0.05
## How far from the middle counts as inside, in cells.
@export var radius_cells: float = 0.95
## Seconds' worth of the three towers' damage each enemy takes.
@export var power_seconds: float = 9.0
@export var stun_seconds: float = 1.0
## Bolts the damage comes in, and the seconds between them.
@export_range(1, 8) var bolts: int = 3
@export var bolt_gap: float = 0.16

@export_group("Look")
@export var cloud: Node3D
@export var flash_light: OmniLight3D
@export var arc_color: Color = Color(0.6, 0.85, 1.0)
## Widths of the cage's arcs and of the bolts from the sky, in cells.
@export var arc_width: float = 0.025
@export var bolt_width: float = 0.045
## Height of the cloud, in cells.
@export var cloud_height: float = 1.6

const FLICKER := 0.06
const BOLT_SECONDS := 0.12

var _towers: Array[Tower] = []
var _middle := Vector3.ZERO
var _length := 1.0
var _cage: MeshInstance3D
var _sky: MeshInstance3D
var _sky_left := 0.0
var _bolts_left := 0
var _next_bolt := 0.0
var _bolt_damage := 0.0
## Enemies inside a moment ago (instance ids).
var _inside: Dictionary[int, bool] = {}
var _shape := RandomNumberGenerator.new()


func _ready() -> void:
	_towers = formation.members()
	var core := formation.core
	_length = core.cell_length
	_middle = core.road_cell_position(core.road.get_cell(formation.cells.keys()[0]))
	_cage = _bolt_mesh(arc_color)
	_sky = _bolt_mesh(arc_color.lightened(0.5))
	cloud.global_position = _middle + Vector3.UP * cloud_height * _length
	flash_light.global_position = _middle + Vector3.UP * 0.8 * _length
	flash_light.omni_range = 3.0 * _length
	flash_light.light_energy = 0.0
	_show_charge(0.0)


func _physics_process(delta: float) -> void:
	var now: Dictionary[int, bool] = {}
	for enemy in targets():
		var id := enemy.get_instance_id()
		now[id] = true
		if not _inside.has(id):
			charge = minf(charge + charge_per_enemy, 1.0)
	_inside = now
	super(delta)
	if _bolts_left > 0:
		_next_bolt -= delta
		if _next_bolt <= 0.0:
			_next_bolt += bolt_gap
			_bolts_left -= 1
			_bolt()


func facts() -> Array[PackedStringArray]:
	var rows := super()
	rows.append_array([
		["Sooner", "%d%% per enemy" % roundi(charge_per_enemy * 100.0)],
		["Damage", "%d to each" % roundi(damage_per_second(formation.members()) * power_seconds)],
		["Stuns for", "%s s" % _short(stun_seconds)],
	] as Array[PackedStringArray])
	return rows


func targets() -> Array[Enemy]:
	return enemies_near(_middle, radius_cells, true)


func _let_go() -> void:
	_bolt_damage = damage_per_second(_towers) * power_seconds / bolts
	_bolts_left = bolts
	_next_bolt = 0.0


## One round of lightning: a bolt from the cloud into everyone inside.
func _bolt() -> void:
	var paths: Array = []
	var from := cloud.global_position
	for enemy in targets():
		if not enemy.is_alive():
			# An overloaded bubble got it first.
			continue
		var start := from + Vector3(_shape.randf_range(-0.4, 0.4), 0.0,
				_shape.randf_range(-0.4, 0.4)) * _length
		paths.append([start, enemy.aim_point()] as Array[Vector3])
		enemy.slow(0.0, stun_seconds)
		enemy.take_damage(_bolt_damage, Damage.Type.SHOCK, true, formation.tally)
	if paths.is_empty():
		# Everyone is gone: it still comes down.
		paths.append([from, _middle] as Array[Vector3])
	_sky.mesh = LightningMesh.build(paths, bolt_width * _length,
			get_viewport().get_camera_3d(), _shape, 5, 0.05)
	_sky_left = BOLT_SECONDS
	flash_light.light_energy = 8.0


func _show_charge(delta: float) -> void:
	@warning_ignore("integer_division")
	_shape.seed = hash([Time.get_ticks_msec() / int(FLICKER * 1000.0), get_instance_id()])
	var paths: Array = []
	for i in _towers.size():
		if is_instance_valid(_towers[i]):
			paths.append([_towers[i].muzzle_position(),
					_towers[(i + 1) % _towers.size()].muzzle_position()] as Array[Vector3])
	_cage.mesh = LightningMesh.build(paths, arc_width * _length * (1.0 + charge),
			get_viewport().get_camera_3d(), _shape, 5, 0.04)
	# Full until its last bolt is down.
	var fullness := 1.0 if _bolts_left > 0 or _sky_left > 0.0 else charge
	var size := lerpf(0.15, 1.0, fullness) * _length
	cloud.scale = Vector3.ONE * lerpf(cloud.scale.x, size, 1.0 if delta == 0.0 else minf(delta * 3.0, 1.0))
	cloud.rotate_y(delta * lerpf(0.2, 1.5, charge))
	flash_light.light_energy = maxf(flash_light.light_energy - delta * 40.0, 0.0)
	_sky_left -= delta
	if _sky_left <= 0.0:
		_sky.mesh = null


func _bolt_mesh(color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	node.material_override = material
	add_child(node)
	node.global_transform = Transform3D.IDENTITY
	return node
