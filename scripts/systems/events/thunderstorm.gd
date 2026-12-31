class_name Thunderstorm
extends StrikeEvent

const SOURCE := &"thunderstorm"
const MASTS := &"storm_masts"

@export_category("Rain")
## What everyone is wet with.
@export var rain: Liquid
## How many times faster burning enemies go out.
@export_range(1.0, 10.0, 0.1) var quench: float = 2.0
## What a flamethrower's damage is multiplied by.
@export_range(0.0, 1.0, 0.05) var flame_damage: float = 0.75

@export_category("Lightning")
## How near a lightning tower must be to catch it, in hexes.
@export_range(0, 6) var rod_reach: int = 2

@export_category("Look")
## Over the whole screen, under the UI. Its material has a `strength`.
@export var gloom: CanvasItem
@export_range(0.1, 10.0, 0.1) var fade_seconds: float = 3.0
## Of a glowing hex whose bolt will be caught.
@export var caught_color := Color(0.45, 0.85, 1.0, 0.75)
@export var bolt_color := Color(0.86, 0.94, 1.0)
## Of the bolt, and the height it comes from, in cells.
@export var bolt_width: float = 0.075
@export var sky_height: float = 9.0
@export var light: OmniLight3D

const BOLT_SECONDS := 0.3

var _slower_flames: Array[StatChange] = []
var _nothing: Array[StatChange] = []
var _strength := 0.0
var _bolt: MeshInstance3D
var _bolt_left := 0.0


func _ready() -> void:
	var change := StatChange.new()
	change.property = &"damage"
	change.amount = flame_damage
	_slower_flames = [change]
	gloom.visible = false
	light.light_energy = 0.0
	light.top_level = true
	_bolt = LightningMesh.make_node(bolt_color)
	_bolt.layers |= ZoomScale.MAP_LAYER
	add_child(_bolt)
	events.tower_builder.add_note_source(SOURCE, note_for)


func _exit_tree() -> void:
	Enemy.rain = null
	Enemy.rain_quench = 1.0


func _start(at_once: bool) -> void:
	super(at_once)
	Enemy.rain = rain
	Enemy.rain_quench = quench
	events.tower_builder.add_changes_source(SOURCE, changes_at)
	get_tree().call_group(Weather.GROUP, &"set_storm", true)


func _stop() -> void:
	super()
	Enemy.rain = null
	Enemy.rain_quench = 1.0
	events.tower_builder.remove_changes_source(SOURCE)
	get_tree().call_group(Weather.GROUP, &"set_storm", false)
	for rod in _rods():
		rod.stored = 0


func changes_at(tower: Tower, _hex: Vector2i) -> Array[StatChange]:
	return _slower_flames if tower is FlameTower else _nothing


func note_for(tower: Tower, hex: Vector2i) -> String:
	if not is_on and not events.is_coming():
		return ""
	var when := "Thunderstorm" if is_on else "Thunderstorm next wave"
	if tower is ChainTower:
		var held: int = tower.stored
		return "%s: catches bolts within %d hexes and stores them%s." % [when, rod_reach,
				", %d now" % held if held > 0 else ""]
	if _rod_near(hex) != null or _mast_for(hex) != HexGrid.NO_HEX:
		return "%s: shielded from lightning here." % when
	if tower is FlameTower:
		return "%s: %d%% less damage in the rain." % [when, roundi((1.0 - flame_damage) * 100.0)]
	return "%s: lightning can knock it out here." % when


func strike(hex: Vector2i) -> void:
	var rod := _rod_near(hex)
	var mast := _mast_for(hex) if rod == null else HexGrid.NO_HEX
	if rod != null:
		rod.store_bolt()
		_show_bolt([rod.muzzle_position()])
	elif mast != HexGrid.NO_HEX:
		var points: Array[Vector3] = [_top_of(mast) + Vector3.UP * _cell() * 0.55]
		var fed := _nearest_rod(mast)
		if fed != null:
			fed.store_bolt()
			points.append(fed.muzzle_position())
		_show_bolt(points)
	else:
		_hit(hex)
		_show_bolt([_top_of(hex)])


func _color_of(hex: Vector2i) -> Color:
	return caught_color if _rod_near(hex) != null or _mast_for(hex) != HexGrid.NO_HEX else danger_color


func _rods() -> Array[ChainTower]:
	var rods: Array[ChainTower] = []
	for tower: Tower in events.tower_builder.towers.values():
		if tower is ChainTower:
			rods.append(tower)
	return rods


func _nearest_rod(hex: Vector2i) -> ChainTower:
	var best: ChainTower = null
	for rod in _rods():
		if best == null or rod.distance_to(hex) < best.distance_to(hex):
			best = rod
	return best


func _rod_near(hex: Vector2i) -> ChainTower:
	var rod := _nearest_rod(hex)
	return rod if rod != null and rod.distance_to(hex) <= rod_reach else null


func _mast_for(hex: Vector2i) -> Vector2i:
	for mast in get_tree().get_nodes_in_group(MASTS):
		var at: Vector2i = mast.caught_at(hex)
		if at != HexGrid.NO_HEX:
			return at
	return HexGrid.NO_HEX


func _show_bolt(points: Array[Vector3]) -> void:
	var sky := points[0] + Vector3(_dice.randf_range(-1.5, 1.5), sky_height, _dice.randf_range(-1.5, 1.5)) * _cell()
	var camera := get_viewport().get_camera_3d()
	var paths: Array = [[sky] as Array[Vector3] + points]
	for i in 2:
		var from := sky.lerp(points[0], _dice.randf_range(0.3, 0.65))
		paths.append([from, from + Vector3(_dice.randf_range(-1.8, 1.8), _dice.randf_range(-2.4, -1.2),
				_dice.randf_range(-1.8, 1.8)) * _cell()] as Array[Vector3])
	_bolt.mesh = LightningMesh.build(paths, bolt_width * _cell(), camera, _dice, 9, 0.045)
	_bolt.global_transform = Transform3D.IDENTITY
	_bolt_left = BOLT_SECONDS
	light.global_position = points[0] + Vector3.UP * _cell() * 0.5
	light.omni_range = _cell() * 4.0
	get_tree().call_group(SkyFlash.GROUP, &"flash", 0.55)


func _process(delta: float) -> void:
	super(delta)
	delta = GameSpeed.real_seconds(delta)
	if _bolt_left > 0.0:
		_bolt_left -= delta
		var share := clampf(_bolt_left / BOLT_SECONDS, 0.0, 1.0)
		(_bolt.material_override as StandardMaterial3D).albedo_color.a = share
		light.light_energy = 6.0 * share if Settings.flashes() else 0.0
		if _bolt_left <= 0.0:
			_bolt.mesh = null
	_strength = move_toward(_strength, 1.0 if is_on else 0.0, delta / fade_seconds)
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var shown := _strength * (1.0 - camera.map_blend if camera != null else 1.0)
	gloom.visible = shown > 0.0
	(gloom.material as ShaderMaterial).set_shader_parameter(&"strength", shown)
