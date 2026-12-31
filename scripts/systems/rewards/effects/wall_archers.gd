class_name WallArchers
extends RewardEffect

@export var damage: float = 3.0
## Seconds between volleys, per settlement.
@export var fire_interval: float = 1.0
## Arrows per volley, each at a different enemy if there are enough.
@export_range(1, 5) var arrows: int = 1
## How high above the settlement's middle the arrows leave from, in hex sizes.
@export var wall_height: float = 0.25
@export var projectile_scene: PackedScene

var _cooldowns: Dictionary[int, float] = {}


func _physics_process(delta: float) -> void:
	var builder := system.road_builder()
	var road := builder.network
	if road == null or projectile_scene == null:
		return
	for index in road.captured:
		var site := road.sites[index]
		if site.is_capital():
			continue
		var left: float = _cooldowns.get(index, 0.0) - delta
		if left > 0.0:
			_cooldowns[index] = left
			continue
		var targets := _targets(site, builder.map.grid)
		if targets.is_empty():
			_cooldowns[index] = 0.0
			continue
		_cooldowns[index] = fire_interval
		for i in arrows:
			_shoot(site, builder.map, targets[i % targets.size()])


static func covered_cells(site: MapSite, grid: HexGrid) -> Dictionary[Vector2i, bool]:
	var covered: Dictionary[Vector2i, bool] = {}
	for hex in site.cells:
		covered[hex] = true
		for direction in 6:
			covered[grid.neighbour(hex, direction)] = true
	return covered


func _targets(site: MapSite, grid: HexGrid) -> Array[Enemy]:
	var targets := Enemy.on_hexes(covered_cells(site, grid))
	targets.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.remaining_distance() < b.remaining_distance())
	return targets


func _shoot(site: MapSite, map: MapGenerator, target: Enemy) -> void:
	var grid := map.grid
	var centre := site.centre(grid)
	var anchor := site.anchor()
	centre.y = grid.surface_y(Vector2(centre.x, centre.z), grid.get_height(anchor)) \
			+ wall_height * grid.hex_size
	var projectile := projectile_scene.instantiate() as Projectile
	projectile.cell_length = HexGrid.SQRT3 * grid.hex_size
	add_child(projectile)
	projectile.global_position = map.global_transform * centre
	projectile.damage_type = Damage.Type.PIERCE
	projectile.launch(target, damage)
