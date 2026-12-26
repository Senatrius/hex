class_name LooseCliff
extends Landmark
## Now and then rocks come down where most enemies are, and take a share of
## their full health, so it counts as much in late waves.

@export var every: float = 9.0
## Share of its full health each enemy hit loses, before armour and what makes
## crushing worse for it. Bosses lose boss_share of that.
@export_range(0.0, 1.0, 0.01) var health_share: float = 0.15
@export_range(0.0, 1.0, 0.05) var boss_share: float = 0.25
## Cells round where they land.
@export var radius_cells: float = 0.9
@export var fall_seconds: float = 0.9
@export_range(1, 20) var rocks: int = 5
@export var rock_mesh: Mesh
## Where they break loose.
@export var top: Node3D
@export var impact_scene: PackedScene = preload("res://scenes/landmarks/rock_dust.tscn")

var _wait := 0.0


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if _wait > 0.0 or not awake:
		return
	var there := passing()
	if there.is_empty():
		return
	_wait = every
	_let_loose(_busiest(there))


## Where rocks let loose now would hit most of `enemies`.
func _busiest(enemies: Array[Enemy]) -> Vector3:
	var spots: Array[Vector3] = []
	for enemy in enemies:
		spots.append(enemy.position_after(fall_seconds))
	var best := spots[0]
	var most := 0
	for spot in spots:
		var count := 0
		for other in spots:
			if _apart(spot, other) <= radius_cells * cell_length():
				count += 1
		if count > most:
			most = count
			best = spot
	return best


func _let_loose(at: Vector3) -> void:
	var size := cell_length()
	for i in rocks:
		var rock := MeshInstance3D.new()
		rock.mesh = rock_mesh
		rock.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
		system.add_child(rock)
		rock.scale = Vector3.ONE * size * randf_range(0.08, 0.15)
		var from := top.global_position + _scatter(0.2)
		var to := at + (_scatter(radius_cells * 0.6) if i > 0 else Vector3.ZERO)
		rock.global_position = from
		var fall := func(t: float) -> void:
			rock.global_position = from.lerp(to, t) + Vector3.UP * size * 1.2 * 4.0 * t * (1.0 - t) * 0.5
			rock.rotation = Vector3(t * 9.0 + i, t * 5.0, i)
		# In step with the enemies: where it lands counts.
		var tween := rock.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.tween_method(fall, 0.0, 1.0, fall_seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		if i == 0:
			tween.tween_callback(_land.bind(at))
		tween.tween_property(rock, "scale", Vector3.ZERO, 0.6)
		tween.tween_callback(rock.queue_free)


func _land(at: Vector3) -> void:
	var dust := impact_scene.instantiate() as Impact
	dust.radius = radius_cells * cell_length()
	system.add_child(dust)
	dust.global_position = at
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.flying \
				or _apart(at, enemy.global_position) > radius_cells * cell_length():
			continue
		var share := health_share * (boss_share if enemy.boss else 1.0)
		enemy.take_damage(enemy.max_health * share, Damage.Type.CRUSH)


func _scatter(cells: float) -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * cells * cell_length()


static func _apart(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
