class_name LightningPylon
extends TowerLandmark
## Feeds lightning towers near it, with an arc from its tip to each of them.

## Where the arcs start.
@export var tip: Node3D
@export var arc_color := Color(0.6, 0.88, 1.0, 0.85)
## Arc width, as a share of a cell.
@export var arc_width: float = 0.025
## Seconds the arcs keep one shape.
@export var flicker: float = 0.07

var _arcs: MeshInstance3D
var _wait := 0.0
var _shape := RandomNumberGenerator.new()


func _ready() -> void:
	super()
	_arcs = MeshInstance3D.new()
	_arcs.name = "Arcs"
	_arcs.top_level = true
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = arc_color
	_arcs.material_override = material
	add_child(_arcs)
	_arcs.global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = flicker
	var paths: Array = []
	for tower in _fed():
		paths.append([tip.global_position, tower.muzzle_position()] as Array[Vector3])
	_arcs.mesh = null if paths.is_empty() else LightningMesh.build(paths,
			arc_width * cell_length(), get_viewport().get_camera_3d(), _shape)


func _fed() -> Array[Tower]:
	var found: Array[Tower] = []
	if not awake:
		return found
	for tower: Tower in system.tower_builder.towers.values():
		if affects(tower) and HexGrid.distance(tower.cell, hex) <= reach:
			found.append(tower)
	return found
