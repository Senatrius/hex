class_name DeepSnow
extends Node3D
## Deep snow on the hexes of regions with a snow_depth: a thick layer on top of
## the ground. Whatever is built on a hex clears it from all of that hex: road,
## a tower, a settlement. Only looks, so far.

const CHECK_SECONDS := 0.1

@export var map: MapGenerator
@export var road_builder: RoadBuilder
@export var tower_builder: TowerBuilder
@export var material: ShaderMaterial

@export_category("Detail")
## Triangles along a hex's edge, near and far, and where far begins (hexes).
@export var near_cuts: int = 8
@export var far_cuts: int = 3
@export var far_from: float = 26.0

## Hexes with snow on them now.
var covered: Dictionary[Vector2i, bool] = {}

## All that have any when nothing is built.
var _snowy: Dictionary[Vector2i, bool] = {}
var _cover: HexCover
var _parts: Array[MeshInstance3D] = []
var _check_in := 0.0


func _ready() -> void:
	map.regions_changed.connect(_build)
	_build()
	# A saved game has loaded by then: its road is clear already.
	_settle.call_deferred()


func _process(delta: float) -> void:
	if _cover == null:
		return
	var camera := get_viewport().get_camera_3d() as RtsCamera
	material.set_shader_parameter(&"map_blend", camera.map_blend if camera != null else 0.0)
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look_again()
	_cover.advance(GameSpeed.real_seconds(delta))


## Works out again where it lies.
func _look_again() -> void:
	var now := _snowy.duplicate()
	if road_builder.network != null:
		for cell in road_builder.network.nodes():
			now.erase(cell.hex)
		now.erase(road_builder.network.camp)
	for hex in tower_builder.towers:
		now.erase(hex)
	for hex in map.site_cells:
		now.erase(hex)
	if now != covered:
		covered = now
		_cover.set_covered(covered)


func _settle() -> void:
	if _cover != null:
		_look_again()
		_cover.finish()


## Finds the snow and lays it.
func _build() -> void:
	for part in _parts:
		part.queue_free()
	_parts.clear()
	_snowy.clear()
	covered = {}
	_cover = null
	var depth := 0.0
	for region in map.map_regions:
		if region.definition.snow_depth <= 0.0:
			continue
		depth = maxf(depth, region.definition.snow_depth)
		for hex in region.cells:
			if map.grid.get_height(hex) > 0 and not map.landmarks.has(hex):
				_snowy[hex] = true
	if _snowy.is_empty():
		return
	_cover = HexCover.new(map.board_cells())
	_cover.apply(material, map.grid)
	material.set_shader_parameter(&"depth", depth * map.grid.hex_size)
	global_transform = map.global_transform
	var chunks: Dictionary[Vector2i, Array] = {}
	for hex in _snowy:
		chunks.get_or_add(HexGrid.axial_to_offset(hex) / 10, []).append(hex)
	var far := far_from * HexGrid.SQRT3 * map.grid.hex_size
	for chunk in chunks:
		for is_far: bool in [false, true]:
			var part := MeshInstance3D.new()
			part.mesh = HexSheet.build(map.grid, chunks[chunk], far_cuts if is_far else near_cuts)
			part.material_override = material
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.extra_cull_margin = depth * map.grid.hex_size * 1.5
			if is_far:
				part.visibility_range_begin = far
			else:
				part.visibility_range_end = far
			add_child(part)
			_parts.append(part)
	_settle()
