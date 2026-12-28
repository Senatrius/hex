class_name CannonTower
extends Tower
## Cannon: slow shells that burst among a squad. Whoever is right where one
## lands is knocked back down the road, and it sets off any PowderKeg near by.

@export_group("Blast")
## Cells the enemies at the centre are knocked back, and how near the centre
## that is, in cells.
@export var knock_cells: float = 0.6
@export var knock_radius_cells: float = 0.3
@export_group("")

## How far off its way a shell skips to stay on the road (cosine): the road may
## turn by 60 degrees.
const SKIP_BEND := 0.4


func _fire(target: Enemy) -> Projectile:
	var shell := super(target)
	shell.landed.connect(_on_shell_landed.bind(global_position, shell.damage, _skips()))
	return shell


## Times its shells skip on (see CannonMod).
func _skips() -> int:
	var skips := 0
	for mod in mods:
		if mod is CannonMod:
			skips = maxi(skips, (mod as CannonMod).skips)
	return skips


## Sends a shell that landed at `point` on, the way it was flying.
func _skip(point: Vector3, along: Vector3, power: float, skips_left: int) -> void:
	var skipping: CannonMod = null
	for mod in mods:
		if mod is CannonMod:
			skipping = mod
	if skipping == null or grid == null:
		return
	var to := _next_landing(point, along, skipping.skip_cells)
	var shell := projectile_scene.instantiate() as Shell
	get_parent().add_child(shell)
	shell.global_position = point
	shell.cell_length = cell_length
	shell.damage_type = damage_type
	shell.source = tally
	shell.hits_fliers = hits_fliers
	shell.landed.connect(_on_shot_landed)
	shell.landed.connect(_on_shell_landed.bind(point, power * skipping.skip_share, skips_left - 1))
	shell.lob(to, power * skipping.skip_share, splash_cells * cell_length)


## Where a shell skipping on from `point` along `along` comes down: on the next
## road cell more or less that way, or straight on, `cells` away.
func _next_landing(point: Vector3, along: Vector3, cells: float) -> Vector3:
	var here := map_transform.affine_inverse() * point
	var ahead := map_transform.basis.inverse() * along
	var way := Vector2(ahead.x, ahead.z).normalized()
	var hex := grid.world_to_axial(here)
	var best: RoadSpot = null
	var most := SKIP_BEND
	for direction in HexGrid.DIRECTIONS:
		if road == null or not road.has_cell(hex + direction):
			continue
		var centre := grid.axial_to_world(hex + direction)
		var turn := Vector2(centre.x - here.x, centre.z - here.z).normalized().dot(way)
		if turn > most:
			most = turn
			best = road.get_cell(hex + direction)
	if best != null:
		return road_cell_position(best)
	var flat := Vector2(here.x, here.z) + way * cells * cell_length
	hex = grid.world_to_axial(Vector3(flat.x, 0.0, flat.y))
	var level := grid.get_height(hex) if grid.has_hex(hex) else 0
	return map_transform * Vector3(flat.x, grid.road_y(flat, level), flat.y)


## It came from `from` and did `power`; `skips_left` is how often it goes on.
func _on_shell_landed(point: Vector3, from: Vector3, power: float, skips_left: int) -> void:
	for node in get_tree().get_nodes_in_group(PowderKeg.GROUP):
		(node as PowderKeg).set_off(point, power, tally)
	if skips_left > 0:
		_skip(point, point - from, power, skips_left)
	var centre := Vector2(point.x, point.z)
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and (hits_fliers or not enemy.flying) \
				and centre.distance_to(Vector2(enemy.global_position.x, enemy.global_position.z)) \
				<= knock_radius_cells * cell_length:
			enemy.knock_back(knock_cells)
