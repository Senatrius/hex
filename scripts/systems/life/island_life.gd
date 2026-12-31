class_name IslandLife
extends Node3D

const BOAT_SHORE := 3
const SHORE_REACH := 2
const KEEP_AWAY := 2

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
## Who lives on an island whose look doesn't say.
@export var kinds: Array[LifeKind] = []

var _homes: Dictionary[LifeKind.Home, Array] = {}
var _nodes: Dictionary[LifeKind, MultiMeshInstance3D] = {}
var _busy: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	global_transform = map.global_transform
	for home: LifeKind.Home in LifeKind.Home.values():
		_homes[home] = []
	_find_homes()
	_find_busy()
	for kind in kinds:
		var node := MultiMeshInstance3D.new()
		node.name = kind.display_name.to_pascal_case()
		node.material_override = kind.material
		node.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind.cast_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_nodes[kind] = node
		_settle(kind)
	road_builder.road_changed.connect(_follow)
	tower_builder.tower_built.connect(_follow.unbind(1))
	tower_builder.tower_sold.connect(_follow.unbind(1))


func _find_homes() -> void:
	var grid := map.grid
	var from_land: Dictionary[Vector2i, int] = {}
	var ring: Array[Vector2i] = []
	for hex in grid.heights:
		if grid.get_height(hex) > 0:
			from_land[hex] = 0
			ring.append(hex)
			_homes[LifeKind.Home.ANYWHERE].append(hex)
			var ground := map.ground_at(hex)
			if grid.is_water(hex):
				_homes[LifeKind.Home.LAKE].append(hex)
			elif ground == HexFeature.Ground.FOREST:
				_homes[LifeKind.Home.WOODS].append(hex)
			elif ground == HexFeature.Ground.GRASS and not map.site_cells.has(hex):
				_homes[LifeKind.Home.MEADOW].append(hex)
	for away in range(1, BOAT_SHORE + 1):
		var next: Array[Vector2i] = []
		for hex in ring:
			for direction in HexGrid.DIRECTIONS:
				var other := hex + direction
				if grid.has_hex(other) and not from_land.has(other):
					from_land[other] = away
					next.append(other)
					if away <= SHORE_REACH:
						_homes[LifeKind.Home.SHORE].append(other)
		ring = next
	for hex in grid.heights:
		if from_land.get(hex, BOAT_SHORE) >= BOAT_SHORE:
			_homes[LifeKind.Home.SEA].append(hex)


func _find_busy() -> bool:
	var before := _busy
	_busy = {}
	var hexes: Array[Vector2i] = []
	if road_builder.network != null:
		hexes.append_array(road_builder.network.road_cells())
	hexes.append_array(tower_builder.occupied.keys())
	for hex in hexes:
		if map.grid.is_water(hex):
			for near in HexGrid.within(hex, KEEP_AWAY):
				_busy[near] = true
	return _busy != before


func _follow() -> void:
	if not _find_busy():
		return
	for kind in kinds:
		if kind.home in [LifeKind.Home.SEA, LifeKind.Home.SHORE, LifeKind.Home.LAKE]:
			_settle(kind)


func _settle(kind: LifeKind) -> void:
	var spots: Array[Vector3] = []
	var sizes: Array[float] = []
	var customs: Array[Color] = []
	var colors: Array[Color] = []
	for start in _starts_of(kind):
		var key := Vector3i((start * 10.0).round())
		var count := kind.least + hash([key, 1]) % (kind.most - kind.least + 1)
		var turn := _dice([key, 2])
		var roams := kind.roams * map.grid.hex_size * lerpf(0.7, 1.3, _dice([key, 3]))
		for i in count:
			var off := Vector2.from_angle(_dice([key, i, 4]) * TAU) * _dice([key, i, 5]) * kind.spread * map.grid.hex_size
			var height := (kind.height + (_dice([key, i, 6]) - 0.5) * minf(kind.spread, kind.height)) * map.grid.hex_size
			spots.append(start + Vector3(off.x, height, off.y))
			sizes.append(lerpf(kind.min_size, kind.max_size, _dice([key, i, 7])))
			customs.append(Color(_dice([key, i, 8]), roams, turn + float(i) * 0.012, _dice([key, i, 9])))
			colors.append(kind.tints[hash([key, i, 10]) % kind.tints.size()])
	var node := _nodes[kind]
	node.multimesh = null
	if spots.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = kind.mesh
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sizes[i]), spots[i]))
		many.set_instance_custom_data(i, customs[i])
		many.set_instance_color(i, colors[i])
	node.multimesh = many


func _starts_of(kind: LifeKind) -> Array[Vector3]:
	var starts: Array[Vector3] = []
	if kind.home == LifeKind.Home.ROOFS:
		starts = map.chimneys()
		starts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return hash(a) < hash(b))
		starts.resize(mini(ceili(starts.size() / float(kind.hexes_each)), kind.most_groups))
		return starts
	var homes: Array = _homes[kind.home].duplicate()
	homes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return hash([a, kind.display_name]) < hash([b, kind.display_name]))
	homes.resize(mini(ceili(homes.size() / float(kind.hexes_each)), kind.most_groups))
	for hex: Vector2i in homes:
		if _busy.has(hex):
			continue
		var at := map.grid.axial_to_world(hex)
		at.y = map.grid.top_y(hex)
		starts.append(at)
	return starts


static func _dice(key: Array) -> float:
	return float(posmod(hash(key), 10007)) / 10007.0
