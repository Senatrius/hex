class_name StormBolt
extends JoinedCombo

const FLICKER := 0.05

## What the ballista's damage is multiplied by.
@export var damage_factor: float = 1.3
## An arc from an enemy it hits does this many seconds' worth of the lightning
## tower's damage.
@export var arc_seconds: float = 0.5
@export_group("Look")
@export var arc_color: Color = Color(0.6, 0.88, 1.0)
@export var show_seconds: float = 0.22
## Width of an arc, in cells.
@export var arc_width: float = 0.03

var _arcs: MeshInstance3D
var _paths: Array = []
var _lasts: PackedFloat32Array = []
var _flicker := 0.0
var _shape := RandomNumberGenerator.new()


func _ready() -> void:
	super()
	weapon.struck.connect(_on_struck)
	_arcs = LightningMesh.make_node(arc_color)
	add_child(_arcs)


func changes() -> Array[StatChange]:
	return [change(&"damage", StatChange.Op.MULTIPLY, damage_factor)]


func facts() -> Array[PackedStringArray]:
	return [
		["Bolts", "%s damage" % percent(damage_factor)],
		["Each hit arcs for", str(roundi(_arc_damage()))],
		["To up to", "%d more" % (_lightning().jumps * _lightning().chains)],
	]


func _lightning() -> ChainTower:
	return helper as ChainTower


func _arc_damage() -> float:
	return helper.damage / maxf(helper.fire_interval, 0.01) * arc_seconds


func _on_struck(enemy: Enemy) -> void:
	var from := _lightning()
	var met: Dictionary[Enemy, bool] = {}
	for i in from.chains:
		var chain := from.chain_from(enemy, met)
		if chain.size() < 2:
			return
		var points: Array[Vector3] = []
		for other in chain:
			met[other] = true
			points.append(other.aim_point())
		met.erase(enemy)
		_paths.append(points)
		_lasts.append(show_seconds)
		from.strike_along(chain.slice(1), _arc_damage())


func _physics_process(delta: float) -> void:
	for i in range(_lasts.size() - 1, -1, -1):
		_lasts[i] -= delta
		if _lasts[i] <= 0.0:
			_lasts.remove_at(i)
			_paths.remove_at(i)
	_flicker -= delta
	if _flicker > 0.0:
		return
	_flicker = FLICKER
	var shown := _paths.duplicate()
	if not Enemy.all().is_empty():
		shown.append([helper.muzzle_position(), weapon.muzzle_position()] as Array[Vector3])
	_arcs.mesh = null if shown.is_empty() else LightningMesh.build(shown, arc_width * weapon.cell_length,
			get_viewport().get_camera_3d(), _shape)
	_arcs.global_transform = Transform3D.IDENTITY


func _release(ballista: Tower) -> void:
	if ballista.struck.is_connected(_on_struck):
		ballista.struck.disconnect(_on_struck)
