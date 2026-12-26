class_name Thunderstorm
extends IslandEvent
## Rain soaks every enemy, so lightning leaps further between them and loses
## nothing, and it puts out fires. Lightning comes down near the road, mostly
## on high ground: the hex glows first, then enemies on it are hurt and stunned,
## and a tower on it is knocked out for a while.
##
## Lightning towers are lightning rods: a bolt that would land near one goes
## into it instead, and it stores it (see ChainTower.store_bolt()). So do
## whatever is in MASTS (a StormMast), for the nearest lightning tower.

const SOURCE := &"thunderstorm"
## Nodes with caught_at(hex: Vector2i) -> Vector2i: where they catch a bolt
## meant for `hex`, or HexGrid.NO_HEX if they don't.
const MASTS := &"storm_masts"

@export_category("Rain")
## What everyone is wet with.
@export var rain: Liquid
## How many times faster burning enemies go out.
@export_range(1.0, 10.0, 0.1) var quench: float = 2.0
## What a flamethrower's damage is multiplied by.
@export_range(0.0, 1.0, 0.05) var flame_damage: float = 0.75

@export_category("Lightning")
## Seconds from one bolt to the next, on average, and how much that varies.
@export_range(0.2, 30.0, 0.1) var bolt_every: float = 3.0
@export_range(0.0, 0.9, 0.05) var uneven: float = 0.35
## Seconds its hex glows before it comes down.
@export_range(0.0, 10.0, 0.1) var warning_seconds: float = 1.8
## How far from the road it may land, in hexes.
@export_range(0, 6) var near_road: int = 1
## It picks this many hexes at random and takes the highest: 1 is anywhere,
## more goes for high ground more often.
@export_range(1, 10) var picks: int = 2
## Enemies this near to it, in cells, are hit.
@export_range(0.1, 3.0, 0.05) var hit_cells: float = 0.85
## Share of its full health each of them loses. Bosses lose boss_share of that.
@export_range(0.0, 1.0, 0.01) var health_share: float = 0.35
@export_range(0.0, 1.0, 0.05) var boss_share: float = 0.25
@export var stun_seconds: float = 1.0
## Seconds a tower is out.
@export_range(0.0, 30.0, 0.5) var out_seconds: float = 5.0
## How near a lightning tower must be to catch it, in hexes.
@export_range(0, 6) var rod_reach: int = 2

@export_category("Look")
## Over the whole screen, under the UI. Its material has a `strength`.
@export var gloom: CanvasItem
@export_range(0.1, 10.0, 0.1) var fade_seconds: float = 3.0
## Of the glowing hex, and of one whose bolt will be caught.
@export var danger_color := Color(1.0, 0.82, 0.30, 0.95)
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
var _dice := RandomNumberGenerator.new()
var _wait := 0.0
## Bolts on their way: hex -> seconds until it lands.
var _coming: Dictionary[Vector2i, float] = {}
var _marks: Dictionary[Vector2i, MeshInstance3D] = {}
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


func _start(_at_once: bool) -> void:
	Enemy.rain = rain
	Enemy.rain_quench = quench
	events.tower_builder.add_changes_source(SOURCE, changes_at)
	get_tree().call_group(Weather.GROUP, &"set_storm", true)
	# The same bolts every time this wave is played on the same road.
	_dice.seed = hash([events.wave_spawner.wave, _map().grid.heights.size()])
	_wait = bolt_every


func _stop() -> void:
	Enemy.rain = null
	Enemy.rain_quench = 1.0
	events.tower_builder.remove_changes_source(SOURCE)
	get_tree().call_group(Weather.GROUP, &"set_storm", false)
	for hex: Vector2i in _coming.keys():
		_forget(hex)
	# What is stored leaks away with the storm.
	for rod in _rods():
		rod.stored = 0


func changes_at(tower: Tower, _hex: Vector2i) -> Array[StatChange]:
	return _slower_flames if tower is FlameTower else _nothing


## For the placing hint and the selected tower's text.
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


func _physics_process(delta: float) -> void:
	if not is_on or not events.wave_spawner.running:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait += bolt_every * _dice.randf_range(1.0 - uneven, 1.0 + uneven)
		var hex := pick_hex()
		if hex != HexGrid.NO_HEX and not _coming.has(hex):
			_coming[hex] = warning_seconds
			_marks[hex] = _make_mark(hex)
	for hex: Vector2i in _coming.keys():
		_coming[hex] -= delta
		if _coming[hex] <= 0.0:
			_forget(hex)
			strike(hex)


## Where the next bolt goes: near the road, on high ground more often than not.
func pick_hex() -> Vector2i:
	var road := events.wave_spawner.road_builder.network
	var grid := _map().grid
	var near: Dictionary[Vector2i, bool] = {}
	for cell in road.nodes():
		for hex in HexGrid.within(cell.hex, near_road):
			if grid.get_height(hex) > 0:
				near[hex] = true
	near.erase(road.camp)
	if near.is_empty():
		return HexGrid.NO_HEX
	var hexes: Array[Vector2i] = near.keys()
	var best := HexGrid.NO_HEX
	for i in picks:
		var hex := hexes[_dice.randi() % hexes.size()]
		if best == HexGrid.NO_HEX or grid.get_height(hex) > grid.get_height(best):
			best = hex
	return best


## Lightning comes down on `hex`, or on whatever catches it.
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


func _hit(hex: Vector2i) -> void:
	var tower: Tower = events.tower_builder.towers.get(hex)
	if tower != null:
		tower.knock_out(out_seconds)
	var at := _top_of(hex)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var gap := enemy.global_position - at
		if Vector2(gap.x, gap.z).length() <= hit_cells * _cell():
			enemy.slow(0.0, stun_seconds)
			enemy.take_damage(enemy.max_health * health_share * (boss_share if enemy.boss else 1.0),
					Damage.Type.SHOCK)


func _rods() -> Array[ChainTower]:
	var rods: Array[ChainTower] = []
	for tower: Tower in events.tower_builder.towers.values():
		if tower is ChainTower:
			rods.append(tower)
	return rods


func _nearest_rod(hex: Vector2i) -> ChainTower:
	var best: ChainTower = null
	for rod in _rods():
		if best == null or HexGrid.distance(rod.cell, hex) < HexGrid.distance(best.cell, hex):
			best = rod
	return best


## The lightning tower that catches a bolt meant for `hex`, or null.
func _rod_near(hex: Vector2i) -> ChainTower:
	var rod := _nearest_rod(hex)
	return rod if rod != null and HexGrid.distance(rod.cell, hex) <= rod_reach else null


func _mast_for(hex: Vector2i) -> Vector2i:
	for mast in get_tree().get_nodes_in_group(MASTS):
		var at: Vector2i = mast.caught_at(hex)
		if at != HexGrid.NO_HEX:
			return at
	return HexGrid.NO_HEX


func _map() -> MapGenerator:
	return events.tower_builder.map


func _cell() -> float:
	return HexGrid.SQRT3 * _map().grid.hex_size


## The middle of `hex`, on the ground, in global space.
func _top_of(hex: Vector2i) -> Vector3:
	var grid := _map().grid
	var at := grid.axial_to_world(hex)
	at.y = grid.surface_y(Vector2(at.x, at.z), grid.get_height(hex))
	return _map().global_transform * at


# --- The look ---

## A bolt from the sky to the first of `points`, and on through the rest.
func _show_bolt(points: Array[Vector3]) -> void:
	var sky := points[0] + Vector3(_dice.randf_range(-1.5, 1.5), sky_height, _dice.randf_range(-1.5, 1.5)) * _cell()
	var camera := get_viewport().get_camera_3d()
	var paths: Array = [[sky] as Array[Vector3] + points]
	# Two that fizzle out on the way down.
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


## A glowing hex, yellow where it is dangerous.
func _make_mark(hex: Vector2i) -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.radial_segments = 6
	disc.rings = 0
	disc.top_radius = _map().grid.hex_size * 0.9
	disc.bottom_radius = disc.top_radius
	disc.height = 0.02
	disc.cap_bottom = false
	mark.mesh = disc
	mark.material_override = MarkMaterial.new(Color.TRANSPARENT)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.layers |= ZoomScale.MAP_LAYER
	add_child(mark)
	# A cylinder's first corner is on Z, a hex's on X.
	mark.global_transform = Transform3D(_map().global_basis * Basis(Vector3.UP, PI / 6.0),
			_top_of(hex) + Vector3.UP * _map().grid.hex_size * 0.05)
	return mark


func _forget(hex: Vector2i) -> void:
	_coming.erase(hex)
	_marks[hex].queue_free()
	_marks.erase(hex)


func _process(delta: float) -> void:
	for hex in _marks:
		var color := danger_color
		if _rod_near(hex) != null or _mast_for(hex) != HexGrid.NO_HEX:
			color = caught_color
		# Brighter and brighter until it lands.
		var near := 1.0 - _coming[hex] / maxf(warning_seconds, 0.01)
		color.a *= lerpf(0.35, 1.0, near * near)
		(_marks[hex].material_override as MarkMaterial).color = color
		_marks[hex].scale = Vector3.ONE * lerpf(1.0, 0.55, near)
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
