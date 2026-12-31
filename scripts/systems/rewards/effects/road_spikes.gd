class_name RoadSpikes
extends RewardEffect

@export_range(2, 10) var every: int = 4
@export var damage: float = 3.0
## Speed while slowed, as a share of normal.
@export_range(0.1, 1.0, 0.05) var slow_factor: float = 0.5
@export var slow_seconds: float = 1.5

@export_group("Look")
@export var spikes_per_cell: int = 5
## Sizes in hex sizes.
@export var spike_height: float = 0.12
@export var spike_radius: float = 0.025
## How far from the cell centre the spikes stand.
@export var spread: float = 0.1
@export var spike_material: Material

var cells: Dictionary[Vector2i, bool] = {}
var spots: Array[RoadSpot] = []
var _layers: Dictionary[Vector3i, bool] = {}

var _hurt_on: Dictionary[int, Vector2i] = {}
var _spikes: MultiMeshInstance3D


func _ready() -> void:
	_spikes = MultiMeshInstance3D.new()
	_spikes.name = "Spikes"
	_spikes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spikes)
	system.road_builder().road_changed.connect(refresh)
	system.wave_spawner.wave_finished.connect(func(_wave: int) -> void: _hurt_on.clear())
	refresh()


func refresh() -> void:
	var builder := system.road_builder()
	var road := builder.network
	cells.clear()
	spots.clear()
	_layers.clear()
	if road != null:
		for cell in road.nodes():
			if road.site_cells.has(cell.hex):
				continue
			var steps := road.depth_of(cell)
			if steps > 0 and steps % every == 0:
				cells[cell.hex] = true
				spots.append(cell)
				_layers[_layer_key(cell.hex, cell.deck)] = true
	_draw(builder.map, road)


func _physics_process(_delta: float) -> void:
	for enemy in Enemy.all():
		if enemy.flying \
				or not _layers.has(_layer_key(enemy.cell, enemy.on_deck())):
			continue
		var id := enemy.get_instance_id()
		if _hurt_on.get(id, HexGrid.NO_HEX) == enemy.cell:
			continue
		_hurt_on[id] = enemy.cell
		enemy.slow(slow_factor, slow_seconds)
		enemy.take_damage(damage, Damage.Type.PIERCE)


func _draw(map: MapGenerator, road: RoadNetwork) -> void:
	var grid := map.grid
	var size := grid.hex_size
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = spike_radius * size
	mesh.height = spike_height * size
	mesh.radial_segments = 4
	mesh.rings = 1
	mesh.material = spike_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = spots.size() * spikes_per_cell
	var i := 0
	for road_cell in spots:
		var centre := road.road_point(road_cell as RoadNetwork.Cell) if road != null \
				else grid.axial_to_world(road_cell.hex)
		for k in spikes_per_cell:
			var angle := TAU * k / maxf(spikes_per_cell - 1, 1)
			var offset := Vector3.ZERO if k == 0 else Vector3(cos(angle), 0.0, sin(angle)) * spread * size
			var spot := centre + offset
			spot.y = road_cell.height(grid, Vector2(spot.x, spot.z)) + 0.5 * spike_height * size
			var lean := Basis() if k == 0 else Basis(Vector3(-offset.z, 0.0, offset.x).normalized(), 0.3)
			multimesh.set_instance_transform(i, Transform3D(lean, spot))
			i += 1
	_spikes.multimesh = multimesh
	_spikes.global_transform = map.global_transform


static func _layer_key(hex: Vector2i, on_deck: bool) -> Vector3i:
	return Vector3i(hex.x, hex.y, 1 if on_deck else 0)
