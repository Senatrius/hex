class_name HexSelector
extends Node3D
## Outlines the hex under the mouse, and selects a hex on left click.
## Picking is pure math against the map's HexGrid (see HexGrid.pick()), so the
## terrain needs no collision shapes. Outlines follow the cell shapes the
## terrain shows (see HexGrid.cell_outline()).

signal hex_selected(hex: Vector2i)
signal selection_cleared
## The hex under the mouse changed. `hex` is HexGrid.NO_HEX when it left the map.
signal hex_hovered(hex: Vector2i)

@export var map: MapGenerator
@export var selection_color: Color = Color(1.0, 0.92, 0.55)
@export var hover_color: Color = Color(1.0, 1.0, 1.0, 0.45)
## Width of the outline band, as a fraction of hex_size.
@export_range(0.01, 0.5) var outline_width: float = 0.08
## How far outlines float above the terrain top, to avoid flickering.
@export var outline_lift: float = 0.01

## The selected hex, or HexGrid.NO_HEX when nothing is selected.
var selected_hex: Vector2i = HexGrid.NO_HEX
## The hex under the mouse, or HexGrid.NO_HEX.
var hovered_hex: Vector2i = HexGrid.NO_HEX

var _selection_outline: MeshInstance3D
var _hover_outline: MeshInstance3D
## Mouse movement only marks the hover as stale; it is picked once per frame
## in _process(), however many motion events arrive.
var _hover_stale := false


func _ready() -> void:
	_hover_outline = _make_outline("HoverOutline", hover_color)
	_selection_outline = _make_outline("SelectionOutline", selection_color)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_stale = true
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select_at(click.position)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _hover_stale:
		_hover_stale = false
		_set_hovered(pick(get_viewport().get_mouse_position()))


## The hex under a screen position, or HexGrid.NO_HEX (sky, outside the map).
func pick(screen_position: Vector2) -> Vector2i:
	var camera := get_viewport().get_camera_3d()
	if camera == null or map == null or map.grid == null:
		return HexGrid.NO_HEX
	# HexGrid works in the map's own space, so bring the ray into it. That way
	# the map node can be moved, rotated or scaled freely.
	var to_map := map.global_transform.affine_inverse()
	var ray_origin := to_map * camera.project_ray_origin(screen_position)
	var ray_direction := (to_map.basis * camera.project_ray_normal(screen_position)).normalized()
	return map.grid.pick(ray_origin, ray_direction)


## Selects whatever hex is under a screen position, or clears the selection if
## there is none.
func select_at(screen_position: Vector2) -> void:
	var hex := pick(screen_position)
	if hex == HexGrid.NO_HEX:
		clear_selection()
	else:
		select(hex)


func select(hex: Vector2i) -> void:
	selected_hex = hex
	_show_outline(_selection_outline, hex)
	_update_hover_visibility()
	hex_selected.emit(hex)


func clear_selection() -> void:
	if selected_hex == HexGrid.NO_HEX:
		return
	selected_hex = HexGrid.NO_HEX
	_selection_outline.visible = false
	_update_hover_visibility()
	selection_cleared.emit()


## Draws the outlines again (their thickness goes by the zoom).
func refresh_outlines() -> void:
	if selected_hex != HexGrid.NO_HEX:
		_show_outline(_selection_outline, selected_hex)
	if hovered_hex != HexGrid.NO_HEX:
		_show_outline(_hover_outline, hovered_hex)
	_update_hover_visibility()


func _set_hovered(hex: Vector2i) -> void:
	if hex == hovered_hex:
		return
	hovered_hex = hex
	if hex != HexGrid.NO_HEX:
		_show_outline(_hover_outline, hex)
	_update_hover_visibility()
	hex_hovered.emit(hex)


## The hover outline hides over the selected hex, which has its own outline.
func _update_hover_visibility() -> void:
	_hover_outline.visible = hovered_hex != HexGrid.NO_HEX and hovered_hex != selected_hex


func _make_outline(outline_name: String, color: Color) -> MeshInstance3D:
	var outline := MeshInstance3D.new()
	outline.name = outline_name
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.visible = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = ZoomScale.MARK_ORDER
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	outline.material_override = material
	outline.layers |= ZoomScale.MAP_LAYER
	add_child(outline)
	return outline


func _show_outline(outline: MeshInstance3D, hex: Vector2i) -> void:
	var grid := map.grid
	var center := grid.axial_to_world(hex)
	outline.mesh = _build_outline_mesh(grid, hex, Vector2(center.x, center.z),
			grid.hex_size * outline_width * ZoomScale.line_scale(), outline_lift)
	# The mesh is built in map space.
	outline.global_transform = map.global_transform
	outline.visible = true


## A cell's outline (HexGrid.cell_outline()) with each edge cut into
## `pieces`, so shapes drawn along it can follow the ground's bumps.
static func ground_outline(grid: HexGrid, hex: Vector2i, pieces: int = 4) -> PackedVector2Array:
	var corners := grid.cell_outline(hex)
	var points := PackedVector2Array()
	for k in corners.size():
		var next := corners[(k + 1) % corners.size()]
		for piece in pieces:
			points.append(corners[k].lerp(next, float(piece) / pieces))
	return points


## A band just inside a cell's border, `lift` above the ground (following its
## bumps).
static func _build_outline_mesh(grid: HexGrid, hex: Vector2i, center: Vector2, width: float,
		lift: float) -> ArrayMesh:
	var border := HexSelector.ground_outline(grid, hex)
	var level := maxi(grid.get_height(hex), 0)
	var count := border.size()
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for point in border:
		var inner := point + (center - point).limit_length(width)
		vertices.append(Vector3(point.x, grid.surface_y(point, level) + lift, point.y))
		vertices.append(Vector3(inner.x, grid.surface_y(inner, level) + lift, inner.y))
	for i in count:
		var outer := i * 2
		var next_outer := ((i + 1) % count) * 2
		indices.append_array([outer, next_outer, outer + 1, outer + 1, next_outer, next_outer + 1])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
