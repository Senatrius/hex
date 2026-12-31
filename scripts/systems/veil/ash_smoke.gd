class_name AshSmoke
extends Veil

const TOP_LEVEL := 6
const TALLEST := 3.0
const EDGE_CROWDING := 1.7

@export_category("Ash clouds")
## What towers, the camp and captured settlements clear of an ash cloud. Road
## clears none of it.
@export_range(0, 12) var cloud_clears: int = 1

@export_category("Smoke")
@export var layer_materials: Array[ShaderMaterial] = []
## Stands on the crater: the highest lava on the map.
@export var plume_scene: PackedScene
## Triangles along a hex's edge, near and far, and where far begins (hexes).
@export var near_cuts: int = 5
@export var far_cuts: int = 3
@export var far_from: float = 26.0

var _cloud: Dictionary[Vector2i, bool] = {}
var _cloud_clearers: Dictionary[Vector2i, int] = {}
var _crater := HexGrid.NO_HEX
var _plume: VolcanoPlume


func set_cloud(hexes: Dictionary[Vector2i, bool]) -> void:
	if hexes != _cloud:
		_cloud = hexes
		_cover_again(0)


func erupt() -> void:
	get_tree().call_group(Weather.GROUP, &"gust", 6.0)
	if _plume != null:
		_plume.erupt()


func _has_changed(clearers: Dictionary[Vector2i, int]) -> bool:
	var before := _cloud_clearers
	_cloud_clearers = _find_cloud_clearers(clearers)
	return super(clearers) or _cloud_clearers != before


func _land() -> void:
	erupt()
	_cover_again(1000, [_crater])


func _find_cloud_clearers(clearers: Dictionary[Vector2i, int]) -> Dictionary[Vector2i, int]:
	var found: Dictionary[Vector2i, int] = {}
	if clearers.is_empty():
		return found
	var road := road_builder.network
	for index: int in road.captured:
		for hex in road.sites[index].cells:
			found[hex] = cloud_clears
	for hex in tower_builder.occupied:
		found[hex] = clearers[hex] if has_beacon else cloud_clears
	for hex in landmark_system.landmarks:
		if clearers.has(hex) and landmark_system.landmarks[hex].sight > 0:
			found[hex] = clearers[hex]
	found[road.camp] = cloud_clears
	return found


func _find_covered() -> Array[Vector2i]:
	var low: Array[Vector2i] = []
	for hex: Vector2i in map.grid.heights:
		var level := map.grid.get_height(hex)
		if level <= TOP_LEVEL and (level > 0 or HexGrid.DIRECTIONS.any(
				func(direction: Vector2i) -> bool: return map.grid.get_height(hex + direction) > 0)):
			low.append(hex)
	return low


func _find_hidden() -> Dictionary[Vector2i, bool]:
	if not has_landed():
		return {}
	var smoke := super()
	if not _cloud.is_empty():
		var cloud := _cloud.duplicate()
		_clear(cloud, _cloud_clearers)
		smoke.merge(cloud)
	return smoke


func _materials() -> Array[ShaderMaterial]:
	return layer_materials


func _make_look() -> void:
	var grid := map.grid
	for material in layer_materials:
		_cover.apply(material, grid)
		material.set_shader_parameter(&"level_height", grid.height_step)
		material.set_shader_parameter(&"sea_height", maxf(grid.water_y, 0.0))
		HexSheet.lay(self, grid, _covered, material, TALLEST * grid.hex_size,
				near_cuts, far_cuts, far_from, EDGE_CROWDING)
	_raise_plume()


func _raise_plume() -> void:
	var most := 0
	for region in map.map_regions:
		if region.definition.ground != HexFeature.Ground.LAVA:
			continue
		for hex in region.cells:
			var level := map.grid.get_height(hex) * 10
			for direction in HexGrid.DIRECTIONS:
				level += 1 if map.region_cells.get(hex + direction, -1) == region.index else 0
			if level > most:
				most = level
				_crater = hex
	if _crater == HexGrid.NO_HEX or plume_scene == null:
		return
	_plume = plume_scene.instantiate()
	_plume.position = map.grid.axial_to_world(_crater) \
			+ Vector3.UP * map.grid.level_to_y(map.grid.get_height(_crater))
	add_child(_plume)
