class_name ChainTower
extends Tower
## Chain lightning: strikes the best enemy in its target cells, then jumps to
## an enemy on the same cell or a neighbouring one, and on from there, up to
## `jumps` times, each hit weaker. Weak against spread-out enemies, strong
## against bunched ones (slows, pins and holds bunch them). Jumps may leave the
## target cells.

## Jumps after the first strike.
@export_range(0, 10) var jumps: int = 4
## Each jump's damage as a share of the one before.
@export_range(0.1, 1.0, 0.05) var damage_falloff: float = 0.8
## How far a jump reaches, in cells (1: the same or a neighbouring cell).
@export_range(0, 3) var jump_cells: int = 1
@export var bolt_color: Color = Color(0.55, 0.85, 1.0)
## Seconds a bolt stays on screen.
@export var bolt_time: float = 0.15
## Bolt width, as a share of a cell.
@export var bolt_width: float = 0.03

var _bolt: MeshInstance3D
var _bolt_left := 0.0
var _material: StandardMaterial3D


func _ready() -> void:
	super()
	_bolt = MeshInstance3D.new()
	_bolt.name = "Bolt"
	_bolt.top_level = true
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = bolt_color
	_bolt.material_override = _material
	add_child(_bolt)


func _process(delta: float) -> void:
	super(delta)
	if _bolt_left > 0.0:
		_bolt_left -= delta
		_material.albedo_color.a = clampf(_bolt_left / bolt_time, 0.0, 1.0)
		if _bolt_left <= 0.0:
			_bolt.mesh = null


func _attack() -> bool:
	var first := find_targets(1)
	if first.is_empty():
		return false
	var chain := chain_from(first[0])
	_aim_at(chain[0])
	var points: Array[Vector3] = [global_transform * (Vector3.UP * muzzle_height)]
	for enemy in chain:
		points.append(enemy.aim_point())
	# Damage after working out the chain: a kill frees the enemy.
	var hit := damage
	for enemy in chain:
		enemy.take_damage(hit)
		hit *= damage_falloff
	_draw_bolt(points)
	return true


## The enemies a strike on `start` hits, in order: from each, the nearest
## enemy not hit yet within jump_cells cells (the one furthest along the road
## on a tie).
func chain_from(start: Enemy) -> Array[Enemy]:
	var chain: Array[Enemy] = [start]
	var hit: Dictionary[Enemy, bool] = {start: true}
	var enemies: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive():
			enemies.append(enemy)
	var current := start
	for i in jumps:
		var best: Enemy = null
		var best_steps := jump_cells + 1
		for enemy in enemies:
			if hit.has(enemy):
				continue
			var steps := HexGrid.distance(current.cell, enemy.cell)
			if steps < best_steps or (steps == best_steps and best != null
					and enemy.remaining_distance() < best.remaining_distance()):
				best = enemy
				best_steps = steps
		if best == null:
			break
		chain.append(best)
		hit[best] = true
		current = best
	return chain


## A jagged ribbon through `points`, facing the camera.
func _draw_bolt(points: Array[Vector3]) -> void:
	var camera := get_viewport().get_camera_3d()
	var width := bolt_width * cell_length
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		# Two kinks per segment.
		var kinked: Array[Vector3] = [a]
		for k in [1, 2]:
			var along := a.lerp(b, k / 3.0)
			var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * a.distance_to(b) * 0.12
			kinked.append(along + jitter)
		kinked.append(b)
		for j in range(1, kinked.size()):
			var p := kinked[j - 1]
			var q := kinked[j]
			var to_camera := (camera.global_position - p) if camera != null else Vector3.UP
			var side := (q - p).cross(to_camera).normalized() * width * 0.5
			mesh.surface_add_vertex(p - side)
			mesh.surface_add_vertex(p + side)
			mesh.surface_add_vertex(q + side)
			mesh.surface_add_vertex(p - side)
			mesh.surface_add_vertex(q + side)
			mesh.surface_add_vertex(q - side)
	mesh.surface_end()
	_bolt.mesh = mesh
	_bolt.global_transform = Transform3D.IDENTITY
	_bolt_left = bolt_time
	_material.albedo_color.a = 1.0
