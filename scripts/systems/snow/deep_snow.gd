class_name DeepSnow
extends Node3D
## Deep snow on the hexes of regions with a snow_depth: a thick layer on top of
## the ground, cleared round towers and buildings, and carved by the road.
##
## Fresh snow on the road slows whoever walks through it. Every one that does
## treads it down a little, until it is a path like any other. Every few waves
## new snow falls and covers it all again. Fire melts it. Fliers and bridges
## are above it.
##
## The layer's shape is a mesh made once; what is gone from it is a picture of
## the island from above that the shader reads, drawn again when it changes.

## New snow has fallen on the road.
signal snow_fell

## Pixels per hex size in the picture.
const DETAIL := 8.0
## Red in the picture for untouched snow (REST in the shader); banks along the
## road are higher.
const REST := 0.8
## What is left of it on a freshly laid road.
const ON_ROAD := 0.3
const REDRAW_SECONDS := 0.1

@export var map: MapGenerator
@export var tower_builder: TowerBuilder
@export var wave_spawner: WaveSpawner
@export var material: ShaderMaterial

@export_category("Rule")
## Speed of walkers in fresh snow, as a part of normal.
@export_range(0.1, 1.0, 0.01) var fresh_speed: float = 0.6
## Grunts it takes to tread a hex down. Bigger ones count for more: as much as
## they are harder to cover (Enemy.coat_factor).
@export_range(1, 100) var treads_needed: int = 12
## New snow falls after every so many waves. 0: never.
@export_range(0, 50) var snowfall_every: int = 5
## What a burning enemy counts for, as many times as usual.
@export var burning_treads: float = 3.0
## What a flamethrower's shot counts for, in every hex of its flames.
@export var flame_treads: float = 0.25

@export_category("Look")
## Triangles along a hex's edge, near and far, and where far begins (hexes).
@export var near_cuts: int = 8
@export var far_cuts: int = 3
@export var far_from: float = 26.0

## Hexes with deep snow.
var cells: Dictionary[Vector2i, bool] = {}
## Grunts that have been through it since the last snow, where any have.
var trodden: Dictionary[Vector2i, float] = {}

var _depth := 0.0
var _parts: Array[MeshInstance3D] = []
var _untouched: Image
var _picture: Image
var _texture: ImageTexture
var _from := Vector2.ZERO
var _dirty := false
var _redraw_in := 0.0
## How trodden each hex looks (0 to 1): follows `trodden` smoothly.
var _looks: Dictionary[Vector2i, float] = {}
## Round brushes by radius in pixels, height and kind.
var _brushes: Dictionary[Vector3i, Image] = {}
## The hex each enemy (by its instance id) was in last.
var _was_in: Dictionary[int, Vector2i] = {}
var _info: Label


func _ready() -> void:
	map.regions_changed.connect(_build)
	map.clearings_changed.connect(func() -> void: _dirty = true)
	tower_builder.tower_built.connect(_on_tower_built)
	wave_spawner.wave_finished.connect(_on_wave_finished)
	_build_ui()
	_build()


func _exit_tree() -> void:
	Enemy.ground_drag.clear()


## How far the snow on `hex` is trodden down: 0 fresh, 1 gone (or none there).
func trodden_share(hex: Vector2i) -> float:
	return clampf(trodden.get(hex, 0.0) / treads_needed, 0.0, 1.0) if cells.has(hex) else 1.0


## The wave after which snow falls next, or 0.
func next_snowfall() -> int:
	return (wave_spawner.wave / snowfall_every + 1) * snowfall_every if snowfall_every > 0 else 0


## New snow on everything.
func snow_again() -> void:
	trodden.clear()
	for hex in cells:
		_update_drag(hex)
	_refresh_info()
	snow_fell.emit()


func tread(hex: Vector2i, weight: float) -> void:
	if not cells.has(hex) or trodden_share(hex) >= 1.0:
		return
	trodden[hex] = trodden.get(hex, 0.0) + weight
	_update_drag(hex)


func _update_drag(hex: Vector2i) -> void:
	var share := trodden_share(hex)
	if share >= 1.0:
		Enemy.ground_drag.erase(hex)
	else:
		Enemy.ground_drag[hex] = lerpf(fresh_speed, 1.0, share)


func _physics_process(_delta: float) -> void:
	if cells.is_empty() or not wave_spawner.running:
		return
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		var id := enemy.get_instance_id()
		if enemy.cell == _was_in.get(id, HexGrid.NO_HEX):
			continue
		_was_in[id] = enemy.cell
		if enemy.is_alive() and not enemy.flying and not enemy.on_deck():
			tread(enemy.cell, _weight_of(enemy))


## How many grunts it treads like.
func _weight_of(enemy: Enemy) -> float:
	return (burning_treads if enemy.is_burning() else 1.0) / maxf(enemy.coat_factor, 0.01)


func _on_tower_built(tower: Tower) -> void:
	if not cells.is_empty() and tower is FlameTower:
		tower.fired.connect(func() -> void:
			for hex in tower.target_cells():
				tread(hex, flame_treads))


func _on_wave_finished(wave: int) -> void:
	_was_in.clear()
	if cells.is_empty():
		return
	if snowfall_every > 0 and wave % snowfall_every == 0:
		snow_again()
		get_tree().call_group(Weather.GROUP, &"gust", 6.0)
		# After the spawner's own words on the wave.
		wave_spawner.add_message.call_deferred("Fresh snow covers the road.")
	_refresh_info()


# --- Saving ---

func save_state() -> Dictionary:
	return {"trodden": trodden}


func load_state(state: Dictionary) -> void:
	trodden.assign(state["trodden"])
	for hex in cells:
		_update_drag(hex)
		_looks[hex] = trodden_share(hex)
	_dirty = true
	_refresh_info()


# --- The layer ---

func _process(delta: float) -> void:
	if cells.is_empty():
		return
	material.set_shader_parameter(&"map_blend", _map_blend())
	for hex: Vector2i in map.clearings(&"road"):
		if cells.has(hex) and _looks.get(hex, 0.0) != trodden_share(hex):
			_looks[hex] = move_toward(_looks.get(hex, 0.0), trodden_share(hex), delta * 0.6)
			_dirty = true
	_redraw_in -= delta
	if _dirty and _redraw_in <= 0.0:
		_redraw_in = REDRAW_SECONDS
		_draw_picture()


func _map_blend() -> float:
	var camera := get_viewport().get_camera_3d() as RtsCamera
	return camera.map_blend if camera != null else 0.0


## Finds the snow and builds the layer.
func _build() -> void:
	for part in _parts:
		part.queue_free()
	_parts.clear()
	cells.clear()
	Enemy.ground_drag.clear()
	_depth = 0.0
	for region in map.map_regions:
		if region.definition.snow_depth <= 0.0:
			continue
		_depth = maxf(_depth, region.definition.snow_depth)
		for hex in region.cells:
			if map.grid.get_height(hex) > 0 and not map.site_cells.has(hex) and not map.landmarks.has(hex):
				cells[hex] = true
	_refresh_info()
	if cells.is_empty():
		return
	for hex in cells:
		_update_drag(hex)
	var chunks: Dictionary[Vector2i, Array] = {}
	for hex in cells:
		var at := HexGrid.axial_to_offset(hex) / 10
		chunks.get_or_add(at, []).append(hex)
	var goes_on := func(hex: Vector2i, other: Vector2i) -> bool:
		return cells.has(hex) and cells.has(other) \
				and map.grid.get_height(hex) == map.grid.get_height(other)
	global_transform = map.global_transform
	var far := far_from * HexGrid.SQRT3 * map.grid.hex_size
	for chunk in chunks:
		for is_far: bool in [false, true]:
			var part := MeshInstance3D.new()
			part.mesh = DeepSnowMesh.build(map.grid, chunks[chunk], goes_on, far_cuts if is_far else near_cuts)
			part.material_override = material
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.extra_cull_margin = _depth * map.grid.hex_size * 1.5
			if is_far:
				part.visibility_range_begin = far
			else:
				part.visibility_range_end = far
			add_child(part)
			_parts.append(part)
	_make_picture()


func _make_picture() -> void:
	var size := map.grid.hex_size
	var bounds := Rect2()
	var is_first := true
	for hex in cells:
		var at := map.grid.axial_to_world(hex)
		bounds = Rect2(at.x, at.z, 0.0, 0.0) if is_first else bounds.expand(Vector2(at.x, at.z))
		is_first = false
	bounds = bounds.grow(size * 1.5)
	_from = bounds.position
	var pixels := Vector2i((bounds.size / size * DETAIL).ceil())
	_untouched = Image.create_empty(pixels.x, pixels.y, false, Image.FORMAT_RGBA8)
	_untouched.fill(Color(REST, REST, REST))
	_picture = _untouched.duplicate()
	_texture = ImageTexture.create_from_image(_picture)
	material.set_shader_parameter(&"left_tex", _texture)
	material.set_shader_parameter(&"left_from", _from)
	material.set_shader_parameter(&"left_size", Vector2(pixels) / DETAIL * size)
	material.set_shader_parameter(&"hex_size", size)
	material.set_shader_parameter(&"board_origin", Vector2(map.grid.origin.x, map.grid.origin.z))
	material.set_shader_parameter(&"depth", _depth * size)
	_dirty = true


## Draws what is left of the snow: banks thrown up beside whatever cleared it,
## then what it cleared. The road first, so towers and buildings win.
func _draw_picture() -> void:
	_dirty = false
	_picture.blit_rect(_untouched, Rect2i(Vector2i.ZERO, _untouched.get_size()), Vector2i.ZERO)
	var layers := map.clearing_layers()
	layers.erase(&"road")
	layers.push_front(&"road")
	# Spots to clear: [middle in pixels, radius in pixels, what is left].
	var spots: Array[Array] = []
	for layer in layers:
		var cleared := map.clearings(layer)
		for hex: Vector2i in cleared:
			var left := 0.0
			if layer == &"road":
				if not _is_near(hex):
					continue
				if cells.has(hex) and not map.site_cells.has(hex):
					left = ON_ROAD * REST * (1.0 - _looks.get(hex, 0.0))
			for clearing: Array in cleared[hex]:
				_add_spots(spots, clearing[0], clearing[1], left)
	# Settlements keep their ground clear.
	for hex in map.site_cells:
		if cells.has(hex):
			var at := map.grid.axial_to_world(hex)
			_add_spots(spots, PackedVector2Array([Vector2(at.x, at.z)]), map.grid.hex_size * 0.95, 0.0)
	for spot in spots:
		_stamp(spot[0], spot[1] * 2.6, 1.0, true)
	for spot in spots:
		_stamp(spot[0], spot[1] * 1.9, spot[2], false)
	_texture.update(_picture)


func _add_spots(spots: Array[Array], line: PackedVector2Array, radius: float, left: float) -> void:
	var to_pixels := DETAIL / map.grid.hex_size
	var last := Vector2.INF
	for i in line.size():
		var from := line[maxi(i - 1, 0)]
		var steps := maxi(ceili(from.distance_to(line[i]) / (radius * 0.5)), 1)
		for step in steps:
			var at := from.lerp(line[i], (step + 1.0) / steps)
			if at.distance_to(last) < radius * 0.4:
				continue
			last = at
			spots.append([(at - _from) * to_pixels, radius * to_pixels, left])


func _is_near(hex: Vector2i) -> bool:
	return cells.has(hex) or HexGrid.DIRECTIONS.any(func(direction: Vector2i) -> bool:
		return cells.has(hex + direction))


func _stamp(at: Vector2, radius: float, value: float, is_bank: bool) -> void:
	var brush := _brush(roundi(radius), value, is_bank)
	_picture.blend_rect(brush, Rect2i(Vector2i.ZERO, brush.get_size()),
			Vector2i(at.round()) - brush.get_size() / 2)


## A soft round brush that takes the snow to `value`. Banks are fainter.
func _brush(radius: int, value: float, is_bank: bool) -> Image:
	var key := Vector3i(radius, roundi(value * 64.0), int(is_bank))
	if not _brushes.has(key):
		var side := radius * 2 + 1
		var brush := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		for x in side:
			for y in side:
				var out := Vector2(x - radius, y - radius).length() / maxf(radius, 1.0)
				var strength := smoothstep(1.0, 0.3, out) * (0.55 if is_bank else 1.0)
				brush.set_pixel(x, y, Color(value, value, value, strength))
		_brushes[key] = brush
	return _brushes[key]


# --- Placeholder UI: a line on the left, until there is a proper HUD ---

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DeepSnowUI"
	add_child(layer)
	_info = Label.new()
	_info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_info.offset_top -= 40.0
	_info.offset_bottom -= 40.0
	_info.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_info)


func _refresh_info() -> void:
	if _info == null:
		return
	_info.visible = not cells.is_empty()
	_info.text = "Fresh snow after wave %d" % next_snowfall() if snowfall_every > 0 else "Deep snow"
	_info.tooltip_text = ("Walkers wade through deep snow at %d%% speed, and frost covers them faster.\n"
			+ "About %d of them tread a hex down to a path. Fire melts it.") % [
			roundi(fresh_speed * 100.0), treads_needed]
