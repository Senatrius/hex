class_name AshSmoke
extends Node3D
## Volcanic smoke over an island (Island.has_smoke), lying on whole hexes. The
## player can't see what is under it, and towers can't aim there. Everything the
## player holds clears the hexes round it, each kind its own number of steps.
##
## The island lies clear until the player lands (places the camp). Then the
## volcano erupts, and the smoke rolls down from it.

## The smoke lies low: ground higher than this stands out of it.
const TOP_LEVEL := 6
const CHECK_SECONDS := 0.1
## Pixels per hex size in the picture of the ground's height.
const DETAIL := 4.0

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var landmark_system: LandmarkSystem

@export_category("Clears")
## How many hexes round it each keeps clear. 0: only its own.
@export_range(0, 12) var road_clears: int = 0
@export_range(0, 12) var tower_clears: int = 2
@export_range(0, 12) var camp_clears: int = 3
@export_range(0, 12) var town_clears: int = 3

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

## Hex -> how many hexes round it are kept clear.
var _clearers: Dictionary[Vector2i, int] = {}
var _cover: HexCover
var _crater := HexGrid.NO_HEX
var _check_in := 0.0
## Round spots for the picture of the ground, by brightness.
var _brushes: Dictionary[int, Image] = {}
var _plume: VolcanoPlume


func _ready() -> void:
	# Physics after the enemies have walked.
	process_physics_priority = 10
	if not is_on:
		set_process(false)
		set_physics_process(false)
		return
	_cover = HexCover.new(map.board_cells())
	_make_layers()
	_raise_plume()
	# After a saved game has loaded.
	_look_round.call_deferred(true)


func _exit_tree() -> void:
	Enemy.smoke = {}


func has_landed() -> bool:
	return road_builder.network != null and road_builder.network.has_camp()


func _physics_process(delta: float) -> void:
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look_round()
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		enemy.visible = not enemy.is_hidden()


## Works out again what is in smoke, if anything that clears it has changed.
func _look_round(at_once := false) -> void:
	var clearers := _find_clearers()
	if clearers == _clearers and not at_once:
		return
	var landed := not at_once and _clearers.is_empty()
	var added := clearers.keys().filter(func(hex: Vector2i) -> bool: return not _clearers.has(hex))
	_clearers = clearers
	hidden = _find_smoke()
	Enemy.smoke = hidden
	if landed:
		# Down from the volcano, all over the island.
		_cover.set_covered(hidden, func(hex: Vector2i) -> int: return HexGrid.distance(hex, _crater))
		get_tree().call_group(Weather.GROUP, &"gust", 6.0)
		if _plume != null:
			_plume.erupt()
	else:
		# Outwards from whatever is new.
		_cover.set_covered(hidden, func(hex: Vector2i) -> int:
			return added.reduce(func(least: int, from: Vector2i) -> int:
				return mini(least, HexGrid.distance(hex, from)), 6))
	if at_once:
		_cover.finish()


func _find_clearers() -> Dictionary[Vector2i, int]:
	var found: Dictionary[Vector2i, int] = {}
	if not has_landed():
		return found
	var road := road_builder.network
	for cell in road.nodes():
		found[cell.hex] = road_clears
	# What the road has reached shows itself.
	for index: int in road.connected_sites():
		for hex in road.sites[index].cells:
			found[hex] = town_clears if road.captured.has(index) else 0
	for hex in landmark_system.landmarks:
		var landmark: Landmark = landmark_system.landmarks[hex]
		if landmark.awake:
			found[hex] = landmark.sight
	for hex in tower_builder.towers:
		found[hex] = tower_clears
	found[road.camp] = camp_clears
	return found


## Everything low enough, and the sea along the shore, but for what is cleared.
func _find_smoke() -> Dictionary[Vector2i, bool]:
	var smoke: Dictionary[Vector2i, bool] = {}
	if not has_landed():
		return smoke
	for hex: Vector2i in map.grid.heights:
		var level := map.grid.get_height(hex)
		if level <= TOP_LEVEL and (level > 0 or HexGrid.DIRECTIONS.any(
				func(direction: Vector2i) -> bool: return map.grid.get_height(hex + direction) > 0)):
			smoke[hex] = true
	for hex in _clearers:
		for other in _within(hex, _clearers[hex]):
			smoke.erase(other)
	return smoke


static func _within(hex: Vector2i, reach: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for q in range(-reach, reach + 1):
		for r in range(maxi(-reach, -q - reach), mini(reach, -q + reach) + 1):
			found.append(hex + Vector2i(q, r))
	return found


# --- The look ---

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var blend := camera.map_blend if camera != null else 0.0
	for material: ShaderMaterial in layer_materials + ([map_material] as Array[ShaderMaterial]):
		material.set_shader_parameter(&"map_blend", blend)
	_cover.advance(GameSpeed.real_seconds(delta))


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
	var from := bounds.position
	var pixels := Vector2i((bounds.size / size * DETAIL).ceil())
	var ground := Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
	ground.fill(Color.BLACK)
	var top := grid.level_to_y(grid.level_count)
	# From low to high, so none of the ground sticks out of the smoke.
	var hexes := grid.heights.keys()
	hexes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return grid.get_height(a) < grid.get_height(b))
	for hex: Vector2i in hexes:
		var level := grid.get_height(hex)
		if level <= 0:
			continue
		var at := grid.axial_to_world(hex)
		_blot(ground, Vector2i(((Vector2(at.x, at.z) - from) * DETAIL / size).round()),
				grid.level_to_y(mini(level, TOP_LEVEL)) / top)
	var settings := {
		&"ground_tex": ImageTexture.create_from_image(ground),
		&"from": from,
		&"size": Vector2(pixels) / DETAIL * size,
		&"top": top,
	}
	var plane := PlaneMesh.new()
	plane.size = settings[&"size"]
	plane.subdivide_width = roundi(plane.size.x / (spacing * size * HexGrid.SQRT3))
	plane.subdivide_depth = roundi(plane.size.y / (spacing * size * HexGrid.SQRT3))
	var middle: Vector2 = from + plane.size * 0.5
	global_transform = map.global_transform
	for material: ShaderMaterial in layer_materials + ([map_material] as Array[ShaderMaterial]):
		_cover.apply(material, grid)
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


## A soft round spot, so the ground runs smoothly from hex to hex.
func _blot(image: Image, at: Vector2i, value: float) -> void:
	var radius := roundi(DETAIL * 2.4)
	var key := roundi(value * 255.0)
	if not _brushes.has(key):
		var side := radius * 2 + 1
		var made := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		for x in side:
			for y in side:
				var rim := radius - Vector2(x - radius, y - radius).length()
				made.set_pixel(x, y, Color(value, value, value, smoothstep(0.0, DETAIL * 1.1, rim)))
		_brushes[key] = made
	var brush := _brushes[key]
	image.blend_rect(brush, Rect2i(Vector2i.ZERO, brush.get_size()), at - brush.get_size() / 2)


func _raise_plume() -> void:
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
				_crater = hex
	if _crater == HexGrid.NO_HEX or plume_scene == null:
		return
	_plume = plume_scene.instantiate()
	add_child(_plume)
	_plume.position = map.grid.axial_to_world(_crater) \
			+ Vector3.UP * map.grid.level_to_y(map.grid.get_height(_crater))
