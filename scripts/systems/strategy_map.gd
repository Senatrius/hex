class_name StrategyMap
extends Node3D
## The strategy map: zoomed out past the camera's limit (or on M), the board
## turns into a flat map seen from above, with a bold road and a token for
## everything that matters: towers, the camp, settlements, spawn points, and
## counters where enemies are. The game goes on underneath, and cards, towers
## and sieges work as on the board; only the drawing changes.
##
## The board's own things are on render layer 1 and vanish by the camera not
## drawing that layer; the map's are on ZoomScale.MAP_LAYER.

## The icons over a settlement: their height, and how high they are, in tokens.
const HELPS_HEIGHT := 0.7
const HELPS_AT := 0.9

@export var camera: RtsCamera
@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
## Shows its buildings. Optional.
@export var settlement_growth: SettlementGrowth
## Shows its landmarks and chests. Optional.
@export var landmark_system: LandmarkSystem
## Shows the road works. Optional.
@export var road_works: RoadWorks
## Its shadows are switched off on the map.
@export var sun: DirectionalLight3D

@export_group("Road")
## Parts of hex_size.
@export_range(0.05, 1.0, 0.01) var road_width: float = 0.34
@export_range(0.0, 0.5, 0.01) var road_outline: float = 0.08
@export var road_color := Color(0.98, 0.93, 0.78)
@export var bridge_color := Color(0.78, 0.60, 0.40)
@export var ladder_color := Color(0.86, 0.52, 0.28)
@export var outline_color := Color(0.25, 0.21, 0.17)

@export_group("Tokens")
## Width of a token, as a part of hex_size, and its smallest size on screen in
## pixels.
@export_range(0.1, 4.0, 0.05) var token_size: float = 1.15
@export_range(4.0, 100.0, 1.0) var min_token_pixels: float = 20.0
## How much bigger the camp's and the settlements' are.
@export_range(0.5, 4.0, 0.05) var site_size: float = 1.35
@export var ours := Color(0.20, 0.38, 0.62)
@export var hostile := Color(0.72, 0.20, 0.16)
@export var neutral := Color(0.48, 0.38, 0.28)
@export var treasure := Color(0.78, 0.58, 0.16)
@export var text_color := Color(0.18, 0.14, 0.11)
@export var disc: Texture2D = preload("res://assets/icons/map/disc.svg")
@export var ring: Texture2D = preload("res://assets/icons/map/ring.svg")
@export var camp_icon: Texture2D = preload("res://assets/icons/map/camp.svg")
@export var spawn_icon: Texture2D = preload("res://assets/icons/map/spawn.svg")

@export_group("Reach")
## Tints the cells towers can shoot into, more for every tower that can.
@export var show_reach := true
@export var reach_color := Color(0.20, 0.42, 0.72, 0.16)

@export_group("Enemies")
## Seconds between updates of the enemy counters: they are reports, not a live
## view.
@export_range(0.1, 10.0, 0.1) var report_interval: float = 1.0
## Enemies this close together (in cells) share a counter.
@export_range(0.5, 10.0, 0.1) var group_cells: float = 2.5
@export_group("")

## Drawing order of the map's parts, which ignore depth. ZoomScale.MARK_ORDER
## (the held piece, outlines on cells) comes between the road and the tokens.
enum Order { REACH = 1, OUTLINE, ROAD, DISC = 7, RING, ICON, TEXT_EDGE, TEXT }

## Seconds between checks whether the tokens are out of date.
const CHECK_INTERVAL := 0.2


## A disc with an icon, a number or both, and text under it.
class Token:
	extends Node3D
	var parts: Array[SpriteBase3D] = []
	var labels: Array[Label3D] = []
	## Compared to an ordinary token.
	var size := 1.0
	var faded := 1.0


var _blend := 0.0
var _reach: MeshInstance3D
var _outline: MeshInstance3D
var _road: MeshInstance3D
var _tokens: Node3D
var _reports: Node3D
## The tokens there should be and those there are, by what they stand for
## (["tower", hex]): [what it shows, how to make it] and [what it shows, Token].
var _wanted: Dictionary[Array, Array] = {}
var _shown: Dictionary[Array, Array] = {}
var _shown_grid: HexGrid
## The cells each tower covered when the reach was last drawn.
var _reach_shown: Dictionary[Vector2i, Array] = {}
var _road_dirty := true
var _check_in := 0.0
var _report_in := 0.0
var _laid_for := 0.0


func _ready() -> void:
	_reach = _make_layer("Reach", Order.REACH)
	_outline = _make_layer("RoadOutline", Order.OUTLINE)
	_road = _make_layer("Road", Order.ROAD)
	_tokens = Node3D.new()
	_tokens.name = "Tokens"
	add_child(_tokens)
	_reports = Node3D.new()
	_reports.name = "EnemyReports"
	add_child(_reports)
	visible = false
	camera.cull_mask &= ~ZoomScale.MAP_LAYER
	# The terrain and outlines are on both layers, so they show either way.
	camera.map_blend_changed.connect(_on_blend_changed)
	road_builder.road_changed.connect(func() -> void: _road_dirty = true)


func _make_layer(layer_name: String, order: int) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = layer_name
	instance.layers = ZoomScale.MAP_LAYER
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.no_depth_test = true
	material.render_priority = order
	instance.material_override = material
	add_child(instance)
	return instance


func _on_blend_changed(blend: float) -> void:
	var was := _blend
	_blend = blend
	visible = blend > 0.0
	map.set_map_blend(blend)
	# Only the board, both while it switches, only the map.
	var board_layer := 1
	if blend <= 0.0:
		camera.cull_mask = (camera.cull_mask | board_layer) & ~ZoomScale.MAP_LAYER
	else:
		camera.cull_mask |= ZoomScale.MAP_LAYER
		if blend >= 1.0:
			camera.cull_mask &= ~board_layer
		else:
			camera.cull_mask |= board_layer
	if sun != null:
		sun.shadow_enabled = blend < 1.0
	if was <= 0.0 and blend > 0.0:
		_check_in = 0.0
		_report_in = 0.0
	for instance: MeshInstance3D in [_reach, _outline, _road]:
		(instance.material_override as StandardMaterial3D).albedo_color.a = blend
	_size_tokens()
	if blend <= 0.0 or blend >= 1.0:
		_refresh_outlines()


func _process(delta: float) -> void:
	if _blend <= 0.0:
		return
	# As often as ever, however fast the game runs.
	delta = GameSpeed.real_seconds(delta)
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_INTERVAL
		_check()
	_report_in -= delta
	if _report_in <= 0.0:
		_report_in = report_interval
		_report_enemies()
	_size_tokens()
	# Outlines get thicker further out; no need to redraw them for every bit.
	if absf(ZoomScale.view_distance / maxf(_laid_for, 0.001) - 1.0) > 0.1:
		_refresh_outlines()


func _refresh_outlines() -> void:
	_laid_for = ZoomScale.view_distance
	road_builder.refresh_outlines()
	tower_builder.refresh_highlight()
	tower_builder.selector.refresh_outlines()
	if settlement_growth != null:
		settlement_growth.refresh_outlines()
	if road_works != null:
		road_works.refresh_outlines()


## Redraws what has changed since the last check.
func _check() -> void:
	if map.grid == null or road_builder.network == null:
		return
	if _road_dirty:
		_road_dirty = false
		_draw_road()
	_draw_tokens()
	_draw_reach()


func _draw_road() -> void:
	var lines := road_builder.road_lines()
	var road := road_builder.network
	var cells := RoadMesh.cell_paths(map.grid, lines[0], lines[1], road.bend, road.path_cache)
	var size := map.grid.hex_size
	_outline.mesh = _strips(cells, (road_width + road_outline * 2.0) * size, true)
	_road.mesh = _strips(cells, road_width * size, false)
	_outline.global_transform = map.global_transform
	_road.global_transform = map.global_transform


## Flat strips along every path, `width` wide.
func _strips(cells: Array[RoadMesh.CellPaths], width: float, as_outline: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell in cells:
		for path: Array in cell.paths:
			for i in path.size() - 1:
				var a: RoadMesh.PathPoint = path[i]
				var b: RoadMesh.PathPoint = path[i + 1]
				st.set_color(outline_color if as_outline else _road_color(b.kind))
				var side_a := _side_at(path, i) * width * 0.5
				var side_b := _side_at(path, i + 1) * width * 0.5
				for point: Vector3 in [a.position - side_a, b.position - side_b, a.position + side_a,
						a.position + side_a, b.position - side_b, b.position + side_b]:
					st.add_vertex(point)
	return st.commit()


func _side_at(path: Array, i: int) -> Vector3:
	var along: Vector3 = path[mini(i + 1, path.size() - 1)].position - path[maxi(i - 1, 0)].position
	return Vector3(-along.z, 0.0, along.x).normalized()


func _road_color(kind: int) -> Color:
	if kind == RoadMesh.KIND_BRIDGE:
		return bridge_color
	return ladder_color if kind == RoadMesh.KIND_LADDER else road_color


## Brings the tokens up to date. Only those that show something new are made
## again: there can be a hundred, and a level-up changes one.
func _draw_tokens() -> void:
	if _shown_grid != map.grid:
		# Another map: everything stands elsewhere.
		_shown_grid = map.grid
		for key in _shown:
			_shown[key][1].queue_free()
		_shown.clear()
		_reach_shown.clear()
	_wanted.clear()
	var road := road_builder.network
	for hex: Vector2i in tower_builder.towers:
		var tower: Tower = tower_builder.towers[hex]
		_want([&"tower", hex], [tower.map_icon, tower.level], _make_tower_token.bind(tower))
	var connected := road.connected_sites()
	for site in map.sites:
		_want([&"site", site.index], [site.cells.size(), connected.has(site.index),
				road.captured.has(site.index), site.raided_waves, site.kind_name,
				site.garrison(), site.reward(), site.helps.duplicate()],
				_make_site_token.bind(site, connected.has(site.index)))
	if settlement_growth != null:
		for placed in settlement_growth.all_placed():
			var raided := map.sites[map.site_cells[placed.hex]].raided_waves > 0
			_want([&"building", placed.hex], [placed.building, raided],
					_make_building_token.bind(placed.hex, placed.building, raided))
	if landmark_system != null:
		for hex in landmark_system.landmarks:
			var landmark := landmark_system.landmarks[hex]
			_want([&"landmark", hex], [landmark.title, landmark.awake],
					_make_landmark_token.bind(landmark))
	if road_works != null:
		for hex in road_works.placed:
			var kind := road_works.placed[hex].kind
			_want([&"work", hex], [kind], _make_plain_token.bind(hex, ours, kind.map_icon, 1.0))
	for exit in road.open_exits():
		_want([&"spawn", exit.cell, exit.node.deck], [], _make_plain_token.bind(
				exit.cell, hostile, spawn_icon, 0.95))
	if road.has_camp():
		_want([&"camp", road.camp], [], _make_plain_token.bind(road.camp, ours, camp_icon, site_size))

	for key: Array in _shown.keys():
		if not _wanted.has(key) or _wanted[key][0] != _shown[key][0]:
			_shown[key][1].queue_free()
			_shown.erase(key)
	for key: Array in _wanted:
		if not _shown.has(key):
			_shown[key] = [_wanted[key][0], _wanted[key][1].call()]
	_size_tokens()


## Asks for a token: `key` says which, `state` is everything it shows, and
## `make` makes it.
func _want(key: Array, state: Array, make: Callable) -> void:
	_wanted[key] = [state, make]


func _make_tower_token(tower: Tower) -> Token:
	var token := _add_token(_tokens, tower.cell, ours, tower.map_icon)
	if tower.level > 1:
		_add_text(token, "%d" % tower.level, Vector2(0.44, 0.40), 0.55, Color.WHITE, outline_color)
	return token


func _make_site_token(site: MapSite, connected: bool) -> Token:
	var color := neutral
	var text := ""
	if road_builder.network.captured.has(site.index):
		color = ours
		text = "Raided" if site.raided_waves > 0 else "+%d gold" % site.reward()
		text = ("%s %s" % [site.kind_name, text]).strip_edges()
	else:
		if connected:
			color = hostile
		text = "Capital" if site.is_capital() else site.kind_name
		text = ("%s %d" % [text, site.garrison()]).strip_edges()
	var token := _add_token(_tokens, _middle_cell(site), color, site.feature.map_icon)
	token.size = site_size * (1.3 if site.is_capital() else 1.0)
	if not text.is_empty():
		_add_name(token, text)
	if not road_builder.network.captured.has(site.index) and not site.helps.is_empty():
		_add_helps(token, site)
	return token


## The towers its buildings help, in a row above it.
func _add_helps(token: Token, site: MapSite) -> void:
	var row := IconRow.of(site.helps)
	var share := HELPS_HEIGHT * row.get_width() / row.get_height()
	# Over other places' names: it is what routes are planned by.
	_add_sprite(token, row, Color.WHITE, Order.TEXT, share)
	(token.parts[-1] as Sprite3D).offset.y = HELPS_AT * row.get_width() / share


func _make_building_token(hex: Vector2i, building: Building, raided: bool) -> Token:
	var token := _add_token(_tokens, hex, ours, building.map_icon)
	if raided:
		token.faded = 0.45
	return token


func _make_landmark_token(landmark: Landmark) -> Token:
	var is_chest := landmark is Chest
	var color := treasure if is_chest else (ours if landmark.awake else neutral)
	var token := _add_token(_tokens, landmark.hex, color, map.landmarks[landmark.hex].map_icon)
	token.size = site_size
	if not is_chest:
		_add_name(token, landmark.title)
	elif landmark.awake:
		# Opened: nothing more to get there.
		token.faded = 0.45
	return token


func _make_plain_token(hex: Vector2i, color: Color, icon: Texture2D, size: float) -> Token:
	var token := _add_token(_tokens, hex, color, icon)
	token.size = size
	return token


## Text under a token.
func _add_name(token: Token, text: String) -> void:
	_add_text(token, text, Vector2(0.0, -0.78), 0.5, text_color, Color(1.0, 0.98, 0.9))


## The site's cell nearest its middle (not one it grew into: a building stands
## there).
func _middle_cell(site: MapSite) -> Vector2i:
	var middle := site.centre(map.grid)
	var best: Vector2i = site.cells[0]
	for cell in site.cells:
		if site.grown.has(cell):
			continue
		if map.grid.axial_to_world(cell).distance_squared_to(middle) \
				< map.grid.axial_to_world(best).distance_squared_to(middle) - 0.001:
			best = cell
	return best


func _add_token(parent: Node3D, hex: Vector2i, color: Color, icon: Texture2D) -> Token:
	var token := Token.new()
	parent.add_child(token)
	var at := map.grid.axial_to_world(hex)
	at.y = map.grid.road_y(Vector2(at.x, at.z), maxi(map.grid.get_height(hex), 0))
	token.global_position = map.global_transform * at
	_add_sprite(token, disc, color, Order.DISC, 1.0)
	_add_sprite(token, ring, Color(1.0, 0.98, 0.9), Order.RING, 1.0)
	if icon != null:
		_add_sprite(token, icon, Color.WHITE, Order.ICON, 0.6)
	return token


func _add_sprite(token: Token, texture: Texture2D, color: Color, order: int, share: float) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = texture
	sprite.modulate = color
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.no_depth_test = true
	sprite.shaded = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.render_priority = order
	sprite.layers = ZoomScale.MAP_LAYER
	# At size 1: a token one world unit across (see _size_tokens()).
	sprite.set_meta(&"pixel_size", share / texture.get_width())
	token.add_child(sprite)
	token.parts.append(sprite)


## Text on or under a token. `at` is its place on screen and `height` its size,
## both in token widths.
func _add_text(token: Token, text: String, at: Vector2, height: float, color: Color,
		edge: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.outline_size = 16
	label.modulate = color
	label.outline_modulate = edge
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.shaded = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	label.render_priority = Order.TEXT
	label.outline_render_priority = Order.TEXT_EDGE
	label.layers = ZoomScale.MAP_LAYER
	label.set_meta(&"pixel_size", height / label.font_size)
	# In pixels of its own text, so it stays put at any size and turn.
	label.offset = at * label.font_size / height
	token.add_child(label)
	token.labels.append(label)


## Tokens cover a part of their hex, but never get smaller on screen than
## min_token_pixels.
func _size_tokens() -> void:
	if map.grid == null:
		return
	var view_height := get_viewport().get_visible_rect().size.y
	var unit_per_pixel := 2.0 * camera.distance * tan(deg_to_rad(camera.fov) * 0.5) / maxf(view_height, 1.0)
	var width := maxf(token_size * map.grid.hex_size, min_token_pixels * unit_per_pixel)
	for group: Node3D in [_tokens, _reports]:
		for node in group.get_children():
			var token := node as Token
			var alpha := _blend * token.faded
			for part in token.parts:
				part.pixel_size = float(part.get_meta(&"pixel_size")) * width * token.size
				part.modulate.a = alpha
			for label in token.labels:
				label.pixel_size = float(label.get_meta(&"pixel_size")) * width * token.size
				label.modulate.a = alpha
				label.outline_modulate.a = alpha


func _draw_reach() -> void:
	_reach.visible = show_reach
	if not show_reach:
		return
	var reach: Dictionary[Vector2i, Array] = {}
	for hex: Vector2i in tower_builder.towers:
		reach[hex] = tower_builder.towers[hex].target_cells()
	if reach == _reach_shown:
		return
	_reach_shown = reach
	var cover: Dictionary[Vector2i, int] = {}
	for hex in reach:
		for cell: Vector2i in reach[hex]:
			if map.grid.has_hex(cell):
				cover[cell] = cover.get(cell, 0) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell in cover:
		var color := reach_color
		color.a = 1.0 - pow(1.0 - reach_color.a, cover[cell])
		st.set_color(color)
		var centre := map.grid.axial_to_world(cell)
		centre.y = map.grid.road_y(Vector2(centre.x, centre.z), maxi(map.grid.get_height(cell), 0))
		var corners := map.grid.corners_2d(cell)
		for k in 6:
			var next := corners[(k + 1) % 6]
			st.add_vertex(centre)
			st.add_vertex(Vector3(corners[k].x, centre.y, corners[k].y))
			st.add_vertex(Vector3(next.x, centre.y, next.y))
	_reach.mesh = st.commit()
	_reach.global_transform = map.global_transform


## Counters where enemies are, on the cell of the foremost of each group.
func _report_enemies() -> void:
	for token in _reports.get_children():
		token.queue_free()
	var enemies: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and enemy.cell != HexGrid.NO_HEX and not enemy.is_hidden():
			enemies.append(enemy)
	enemies.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.remaining_distance() < b.remaining_distance())
	var near := group_cells * HexGrid.SQRT3 * map.grid.hex_size
	var groups: Array = []  # [leader, count]
	for enemy in enemies:
		var joined := false
		for group: Array in groups:
			if (group[0] as Enemy).global_position.distance_to(enemy.global_position) <= near:
				group[1] += 1
				joined = true
				break
		if not joined:
			groups.append([enemy, 1])
	for group: Array in groups:
		var token := _add_token(_reports, (group[0] as Enemy).cell, hostile, null)
		_add_text(token, "%d" % group[1], Vector2.ZERO, 0.62 if group[1] < 100 else 0.45,
				Color.WHITE, hostile.darkened(0.4))
	_size_tokens()
