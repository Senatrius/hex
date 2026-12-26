class_name AshSmoke
extends Node3D
## Volcanic smoke over an island (Island.has_smoke). Towers can't aim at what
## is in it, and the player can't see it either. The camp, captured
## settlements, towers and awake lookouts (Landmark.sight) keep it away round
## them, and what one of them sees, every tower sees.
##
## The island lies clear until the player lands (places the camp): then it rolls
## in. Every few waves the volcano erupts and the smoke rolls back in: everything
## sees less far then, and one hex further again after each wave.

## The volcano has erupted.
signal erupted

## Pixels per hex size in the picture of where it lies.
const DETAIL := 4.0
## The smoke lies low: ground higher than this stands out of it.
const TOP_LEVEL := 6
const CHECK_SECONDS := 0.1
## How fast it draws back or rolls in, in hexes per second.
const CREEP := 2.5
## Seconds it takes to roll in over the whole island at first.
const ROLL_IN := 3.0

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var wave_spawner: WaveSpawner
@export var landmark_system: LandmarkSystem

@export_category("Rule")
## The volcano erupts after every so many waves.
@export_range(1, 50) var erupts_every: int = 5
## How far each sees right after an eruption, and at most, in hexes.
@export var camp_sight := Vector2i(4, 6)
@export var town_sight := Vector2i(3, 5)
@export var tower_sight := Vector2i(1, 2)

@export_category("Look")
@export var layer_materials: Array[ShaderMaterial] = []
@export var map_material: ShaderMaterial
## Stands on the crater: the highest lava on the map.
@export var plume_scene: PackedScene
## How finely the smoke billows: the gap between its mesh's points, in hexes.
@export_range(0.2, 2.0, 0.05) var spacing: float = 0.3

## Whether there is any on this island. Set by IslandScene.
var is_on := false
## Hexes in smoke.
var hidden: Dictionary[Vector2i, bool] = {}

## Hex -> how far it sees, for all that does.
var _seeing: Dictionary[Vector2i, int] = {}
## The same as drawn now, following it smoothly.
var _drawn: Dictionary[Vector2i, float] = {}
## How much of the smoke has rolled in, as drawn: 0 before landing.
var _cover := 0.0
var _check_in := 0.0
var _everywhere: Image
var _picture: Image
var _texture: ImageTexture
var _from := Vector2.ZERO
var _brushes: Dictionary[int, Image] = {}
var _plume: VolcanoPlume
var _info: Label


func _ready() -> void:
	# Physics after the enemies have walked.
	process_physics_priority = 10
	if not is_on:
		set_process(false)
		set_physics_process(false)
		return
	wave_spawner.wave_finished.connect(_on_wave_finished)
	tower_builder.add_note_source(&"smoke", _note_at)
	_build_ui()
	_make_layers()
	_raise_plume()
	# After a saved game has loaded.
	_look_round.call_deferred(true)


func _exit_tree() -> void:
	Enemy.smoke = {}


## Waves finished since the last eruption; plenty before the first.
func calm_waves() -> int:
	var finished := wave_spawner.wave - (1 if wave_spawner.running else 0)
	return finished % erupts_every if finished >= erupts_every else 99


## The wave after which it erupts next.
func next_eruption() -> int:
	var finished := wave_spawner.wave - (1 if wave_spawner.running else 0)
	return (finished / erupts_every + 1) * erupts_every


func has_landed() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func _sight(range_of: Vector2i) -> int:
	return mini(range_of.x + calm_waves(), range_of.y)


func _physics_process(delta: float) -> void:
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look_round()
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		enemy.visible = not enemy.is_hidden()


## Works out again what is in smoke, if what sees has changed.
func _look_round(at_once := false) -> void:
	var seeing: Dictionary[Vector2i, int] = {}
	var road := road_builder.network
	if has_landed():
		seeing[road.camp] = _sight(camp_sight)
		for index: int in road.captured:
			for hex in road.sites[index].cells:
				seeing[hex] = _sight(town_sight)
	for hex: Vector2i in tower_builder.towers:
		seeing[hex] = _sight(tower_sight)
	for hex in landmark_system.landmarks:
		var landmark: Landmark = landmark_system.landmarks[hex]
		if landmark.awake and landmark.sight > 0:
			seeing[hex] = landmark.sight
	if seeing == _seeing and not at_once:
		return
	var landed := not at_once and _seeing.is_empty() and not seeing.is_empty()
	_seeing = seeing
	hidden.clear()
	var lies_on: Dictionary = map.grid.heights if has_landed() else {}
	for hex: Vector2i in lies_on:
		if map.grid.get_height(hex) > 0 and map.grid.get_height(hex) <= TOP_LEVEL:
			hidden[hex] = true
	for hex in seeing:
		for other in _within(hex, seeing[hex]):
			hidden.erase(other)
	Enemy.smoke = hidden
	if landed and _plume != null:
		_plume.erupt()
	if at_once:
		_cover = 1.0 if has_landed() else 0.0
		_drawn.clear()
		for hex in seeing:
			_drawn[hex] = seeing[hex]
		_draw_picture()
	_refresh_info()


static func _within(hex: Vector2i, reach: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			found.append(hex + Vector2i(q, r))
	return found


func _on_wave_finished(wave: int) -> void:
	if wave % erupts_every != 0:
		_refresh_info()
		return
	if _plume != null:
		_plume.erupt()
	get_tree().call_group(Weather.GROUP, &"gust", 8.0)
	# After the spawner's own words on the wave.
	wave_spawner.add_message.call_deferred("The volcano erupts: the smoke rolls back in.")
	erupted.emit()
	_refresh_info()


## How much of the road `tower` would cover from `hex` is in smoke, for the
## player.
func _note_at(tower: Tower, hex: Vector2i) -> String:
	var own := _sight(tower_sight)
	var blind := 0
	for cell: Vector2i in tower.covered_cells_at(hex, tower.facing):
		if hidden.has(cell) and HexGrid.distance(cell, hex) > own and road_builder.network.has_cell(cell):
			blind += 1
	return "%d of its road cells %s in smoke." % [blind, "is" if blind == 1 else "are"] if blind > 0 else ""


# --- The look ---

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var blend := camera.map_blend if camera != null else 0.0
	_cover = move_toward(_cover, 1.0 if has_landed() else 0.0, delta / ROLL_IN)
	for material: ShaderMaterial in layer_materials + ([map_material] as Array[ShaderMaterial]):
		material.set_shader_parameter(&"map_blend", blend)
		material.set_shader_parameter(&"cover", _cover)
	var changed := false
	for hex: Vector2i in _seeing:
		if not _drawn.has(hex):
			_drawn[hex] = 0.0
	for hex: Vector2i in _drawn.keys():
		var wanted: float = _seeing.get(hex, 0)
		if _drawn[hex] == wanted and _seeing.has(hex):
			continue
		_drawn[hex] = move_toward(_drawn[hex], wanted, CREEP * delta)
		changed = true
		if _drawn[hex] <= 0.0 and not _seeing.has(hex):
			_drawn.erase(hex)
	if changed:
		_draw_picture()


func _make_layers() -> void:
	var grid := map.grid
	var size := grid.hex_size
	var bounds := Rect2()
	var is_first := true
	for hex in grid.heights:
		if grid.get_height(hex) > 0:
			var at := grid.axial_to_world(hex)
			bounds = Rect2(at.x, at.z, 0.0, 0.0) if is_first else bounds.expand(Vector2(at.x, at.z))
			is_first = false
	bounds = bounds.grow(size * 3.0)
	_from = bounds.position
	var pixels := Vector2i((bounds.size / size * DETAIL).ceil())
	_everywhere = Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
	_everywhere.fill(Color.BLACK)
	var ground := Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
	ground.fill(Color.BLACK)
	var top := grid.level_to_y(grid.level_count)
	for hex in grid.heights:
		var level := grid.get_height(hex)
		if level <= 0:
			continue
		var at := _to_pixels(hex)
		if level <= TOP_LEVEL:
			_blot(_everywhere, at, roundi(DETAIL * 2.0), 1.0)
		_blot(ground, at, roundi(DETAIL * 2.4), grid.level_to_y(mini(level, TOP_LEVEL - 2)) / top)
	_picture = _everywhere.duplicate()
	_texture = ImageTexture.create_from_image(_picture)
	var settings := {
		&"where_tex": _texture,
		&"ground_tex": ImageTexture.create_from_image(ground),
		&"from": _from,
		&"size": Vector2(pixels) / DETAIL * size,
		&"hex_size": size,
		&"top": top,
	}
	var plane := PlaneMesh.new()
	plane.size = settings[&"size"]
	plane.subdivide_width = roundi(plane.size.x / (spacing * size * HexGrid.SQRT3))
	plane.subdivide_depth = roundi(plane.size.y / (spacing * size * HexGrid.SQRT3))
	var middle: Vector2 = _from + plane.size * 0.5
	global_transform = map.global_transform
	for material: ShaderMaterial in layer_materials + ([map_material] as Array[ShaderMaterial]):
		for setting: StringName in settings:
			material.set_shader_parameter(setting, settings[setting])
		var layer := MeshInstance3D.new()
		layer.mesh = plane
		layer.material_override = material
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.extra_cull_margin = top * 2.0
		layer.position = Vector3(middle.x, 0.0, middle.y)
		if material == map_material:
			layer.layers = ZoomScale.MAP_LAYER
		add_child(layer)


## Smoke everywhere, with a soft hole round everything that sees.
func _draw_picture() -> void:
	_picture.blit_rect(_everywhere, Rect2i(Vector2i.ZERO, _everywhere.get_size()), Vector2i.ZERO)
	for hex in _drawn:
		# To the middle of the last hex's outer half.
		_blot(_picture, _to_pixels(hex), roundi((_drawn[hex] + 0.75) * 1.66 * DETAIL), 0.0)
	_texture.update(_picture)


func _to_pixels(hex: Vector2i) -> Vector2i:
	var at := map.grid.axial_to_world(hex)
	return Vector2i(((Vector2(at.x, at.z) - _from) * DETAIL / map.grid.hex_size).round())


func _blot(image: Image, at: Vector2i, radius: int, value: float) -> void:
	var key := radius * 256 + roundi(value * 255.0)
	if not _brushes.has(key):
		var side := radius * 2 + 1
		var brush := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		for x in side:
			for y in side:
				var rim := radius - Vector2(x - radius, y - radius).length()
				brush.set_pixel(x, y, Color(value, value, value, smoothstep(0.0, DETAIL * 1.1, rim)))
		_brushes[key] = brush
	var brush := _brushes[key]
	image.blend_rect(brush, Rect2i(Vector2i.ZERO, brush.get_size()), at - brush.get_size() / 2)


func _raise_plume() -> void:
	var crater := HexGrid.NO_HEX
	var most := 0
	for region in map.map_regions:
		if region.definition.ground != HexFeature.Ground.LAVA:
			continue
		for hex in region.cells:
			var level := map.grid.get_height(hex) * 10
			# In the middle of the crater, not on its edge.
			for direction in HexGrid.DIRECTIONS:
				level += 1 if map.region_cells.get(hex + direction, -1) == region.index else 0
			if level > most:
				most = level
				crater = hex
	if crater == HexGrid.NO_HEX or plume_scene == null:
		return
	_plume = plume_scene.instantiate()
	add_child(_plume)
	_plume.position = map.grid.axial_to_world(crater) \
			+ Vector3.UP * map.grid.level_to_y(map.grid.get_height(crater))


# --- Placeholder UI: a line on the left, until there is a proper HUD ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "AshSmokeUI"
	add_child(layer)
	_info = Label.new()
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_info.offset_top -= 40.0
	_info.offset_bottom -= 40.0
	_info.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_info)


func _refresh_info() -> void:
	_info.text = "Eruption after wave %d" % next_eruption()
	_info.tooltip_text = ("Towers can't aim into the smoke. What one sees, all see:\n"
			+ "towers %d hexes, captured settlements %d, the camp %d, awake watchtowers more.\n"
			+ "An eruption brings the smoke back in; it clears a hex further after each wave.") % [
			_sight(tower_sight), _sight(town_sight), _sight(camp_sight)]
