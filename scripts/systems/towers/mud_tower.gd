class_name MudTower
extends Tower
## Doesn't attack: it turns its target cells to mud, drawn on the map, and
## every enemy standing in them moves at slow_factor of its speed (see
## Enemy.slow()). Feeds the towers around it bunched-up, slow enemies.

## Speed in the mud, as a share of normal.
@export_range(0.1, 1.0, 0.05) var slow_factor: float = 0.5
## How long the slow lasts after leaving the mud, in seconds.
@export var slow_linger: float = 0.3
@export var mud_color: Color = Color(0.36, 0.26, 0.15, 0.75)
## Mud patch radius, as a share of a hex's size.
@export_range(0.3, 1.0, 0.05) var patch_size: float = 0.8

var _mud: MultiMeshInstance3D


func _ready() -> void:
	super()
	if grid != null:
		_draw_mud()


func _attack() -> bool:
	var stuck := find_targets(1 << 16)
	for enemy in stuck:
		enemy.slow(slow_factor, slow_linger)
	return not stuck.is_empty()


## A flat, slightly rough patch on every target cell on the map.
func _draw_mud() -> void:
	var size := grid.hex_size
	var patch := CylinderMesh.new()
	patch.top_radius = patch_size * size
	patch.bottom_radius = patch_size * size
	patch.height = 0.02 * size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = mud_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.35
	patch.material = material
	var cells: Array[Vector2i] = []
	for hex in target_cells():
		if grid.has_hex(hex) and grid.get_height(hex) > 0:
			cells.append(hex)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = cells.size()
	for i in cells.size():
		# Above the road ribbon, so mud on the road shows.
		var spot := cell_position(cells[i], true) + map_transform.basis.y.normalized() * 0.05 * size
		# A little turned per cell, so the patches don't look stamped.
		var turn := Basis(Vector3.UP, 0.15 * sin(cells[i].x * 1.7 + cells[i].y * 2.3))
		multimesh.set_instance_transform(i, Transform3D(map_transform.basis * turn, spot))
	_mud = MultiMeshInstance3D.new()
	_mud.name = "Mud"
	_mud.top_level = true
	_mud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mud.multimesh = multimesh
	add_child(_mud)
	_mud.global_transform = Transform3D.IDENTITY


func stat_summary() -> String:
	return "slows to %d%% speed" % roundi(slow_factor * 100.0)
