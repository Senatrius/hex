class_name HexSelector
extends Node3D
## Selects the hex under the mouse on left click and outlines it.
## Picking is pure math against the map's HexGrid (see HexGrid.pick()), so the
## terrain needs no collision shapes.

signal hex_selected(hex: Vector2i)
signal selection_cleared

@export var map: MapGenerator
@export var outline_color: Color = Color(1.0, 0.92, 0.55)
## Width of the outline band, as a fraction of hex_size.
@export_range(0.01, 0.5) var outline_width: float = 0.08
## How far the outline floats above the terrain top, to avoid flickering.
@export var outline_lift: float = 0.01

## The selected hex, or HexGrid.NO_HEX when nothing is selected.
var selected_hex: Vector2i = HexGrid.NO_HEX

var _outline: MeshInstance3D


func _ready() -> void:
	_outline = MeshInstance3D.new()
	_outline.name = "SelectionOutline"
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.visible = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = outline_color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_outline.material_override = material
	add_child(_outline)


func _unhandled_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select_at(click.position)
		get_viewport().set_input_as_handled()


## Selects whatever hex is under a screen position, or clears the selection if
## there is none (sky, or outside the map).
func select_at(screen_position: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or map == null or map.grid == null:
		return

	# HexGrid works in the map's own space, so bring the ray into it. That way
	# the map node can be moved, rotated or scaled freely.
	var to_map := map.global_transform.affine_inverse()
	var ray_origin := to_map * camera.project_ray_origin(screen_position)
	var ray_direction := (to_map.basis * camera.project_ray_normal(screen_position)).normalized()

	var hex := map.grid.pick(ray_origin, ray_direction)
	if hex == HexGrid.NO_HEX:
		clear_selection()
	else:
		select(hex)


func select(hex: Vector2i) -> void:
	var grid := map.grid
	selected_hex = hex
	if _outline.mesh == null:
		_outline.mesh = _build_outline_mesh(grid)
	var center := grid.axial_to_world(hex)
	center.y = grid.level_to_y(grid.get_height(hex)) + outline_lift
	_outline.global_transform = map.global_transform * Transform3D(Basis(), center)
	_outline.visible = true
	hex_selected.emit(hex)


func clear_selection() -> void:
	if selected_hex == HexGrid.NO_HEX:
		return
	selected_hex = HexGrid.NO_HEX
	_outline.visible = false
	selection_cleared.emit()


## A flat hexagonal band around (0, 0, 0), just inside the hex's edge.
func _build_outline_mesh(grid: HexGrid) -> ArrayMesh:
	var outer_radius := grid.hex_size * 0.97
	var inner_radius := outer_radius - grid.hex_size * outline_width
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for corner in 6:
		# Same corner directions as HexGrid.CORNER_OFFSETS: 60 degrees apart,
		# starting at +X and turning towards +Z.
		var direction := Vector3(cos(corner * PI / 3.0), 0.0, sin(corner * PI / 3.0))
		vertices.append(direction * outer_radius)
		vertices.append(direction * inner_radius)
	for corner in 6:
		var outer := corner * 2
		var inner := outer + 1
		var next_outer := (outer + 2) % 12
		var next_inner := next_outer + 1
		indices.append_array([outer, next_outer, inner, inner, next_outer, next_inner])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
