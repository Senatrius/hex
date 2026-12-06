class_name PontoonTower
extends Tower
## Pontoon: built only on water. Its harpoon hits the best enemy in its cells:
## one weak enough (see execute_rule) is dragged into the water and killed
## outright, a finisher for tanky enemies; any other takes `damage` and is
## pulled back `pull_cells` along the road.

enum ExecuteRule {
	## At or below `execute_share` of its full health.
	SHARE_OF_HEALTH,
	## At or below `execute_health`.
	FLAT_HEALTH,
}

@export var execute_rule: ExecuteRule = ExecuteRule.SHARE_OF_HEALTH
@export_range(0.05, 1.0, 0.05) var execute_share: float = 0.35
@export var execute_health: float = 10.0
## Cells a harpooned enemy that isn't killed is pulled back.
@export var pull_cells: float = 1.0
@export var rope_color: Color = Color(0.3, 0.22, 0.14)
## Rope colour when it drags an enemy under.
@export var kill_color: Color = Color(0.75, 0.15, 0.1)
## Seconds the rope stays on screen.
@export var rope_time: float = 0.3
## Rope width, as a share of a cell.
@export var rope_width: float = 0.02

var _rope: MeshInstance3D
var _rope_left := 0.0
var _material: StandardMaterial3D


func _ready() -> void:
	super()
	_rope = MeshInstance3D.new()
	_rope.name = "Rope"
	_rope.top_level = true
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rope.material_override = _material
	add_child(_rope)


func _process(delta: float) -> void:
	super(delta)
	if _rope_left > 0.0:
		_rope_left -= delta
		_material.albedo_color.a = clampf(_rope_left / rope_time, 0.0, 1.0)
		if _rope_left <= 0.0:
			_rope.mesh = null


## Whether the harpoon would drag `enemy` under.
func can_execute(enemy: Enemy) -> bool:
	if execute_rule == ExecuteRule.FLAT_HEALTH:
		return enemy.health <= execute_health
	return enemy.health <= execute_share * enemy.max_health


func _attack() -> bool:
	var targets := find_targets(1)
	if targets.is_empty():
		return false
	var enemy := targets[0]
	_aim_at(enemy)
	var executed := can_execute(enemy)
	_draw_rope(global_transform * (Vector3.UP * muzzle_height), enemy.aim_point(),
			kill_color if executed else rope_color)
	if executed:
		# Dragged under: whatever health it has left.
		enemy.take_damage(enemy.health + 1.0)
	else:
		enemy.pull_back(pull_cells)
		enemy.take_damage(damage)
	return true


func _draw_rope(from: Vector3, to: Vector3, color: Color) -> void:
	var camera := get_viewport().get_camera_3d()
	var to_camera := (camera.global_position - from) if camera != null else Vector3.UP
	var side := (to - from).cross(to_camera).normalized() * rope_width * cell_length * 0.5
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in [from - side, from + side, to + side, from - side, to + side, to - side]:
		mesh.surface_add_vertex(vertex)
	mesh.surface_end()
	_rope.mesh = mesh
	_rope.global_transform = Transform3D.IDENTITY
	_material.albedo_color = color
	_rope_left = rope_time
