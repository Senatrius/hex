class_name IslandPicture
## Draws a map as a flat picture, in the strategy map's colours.


## The land of `data` as a mesh in the XY plane, around its middle, hexes one
## unit from middle to corner. `generator` knows what the painted numbers mean
## and gives the colours; it needn't be in the tree.
static func build(data: HexMapData, generator: MapGenerator) -> ArrayMesh:
	var grid := HexGrid.from_data(data, generator.level_count, 1.0, 1.0)
	var land: Array[Vector2i] = []
	var bounds := Rect2()
	for hex in grid.heights:
		if grid.get_height(hex) <= 0:
			continue
		var at := _flat(grid, hex)
		bounds = Rect2(at, Vector2.ZERO) if land.is_empty() else bounds.expand(at)
		land.append(hex)
	var middle := bounds.get_center()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	# Shallow water round the coast first, the land over it.
	for hex in land:
		if _is_coast(grid, hex):
			_add_hex(points, colors, _flat(grid, hex) - middle, 2.6, generator.board.map_shallow)
	for hex in land:
		_add_hex(points, colors, _flat(grid, hex) - middle, 1.02, _color_of(data, grid, hex, generator))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	if not points.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var at := grid.axial_to_world(hex)
	return Vector2(at.x, at.z)


static func _is_coast(grid: HexGrid, hex: Vector2i) -> bool:
	for direction in HexGrid.DIRECTIONS:
		if grid.get_height(hex + direction) <= 0:
			return true
	return false


static func _add_hex(points: PackedVector2Array, colors: PackedColorArray, at: Vector2,
		size: float, color: Color) -> void:
	for k in range(1, 5):
		for corner: int in [0, k, k + 1]:
			points.append(at + Vector2.from_angle(corner * PI / 3.0) * size)
			colors.append(color)


static func _color_of(data: HexMapData, grid: HexGrid, hex: Vector2i, generator: MapGenerator) -> Color:
	var board := generator.board
	var spot := HexGrid.axial_to_offset(hex)
	var feature := data.get_feature(spot.x, spot.y)
	if feature > 0 and feature <= generator.features.size() \
			and generator.features[feature - 1].site == HexFeature.Site.SETTLEMENT:
		return board.map_town
	var open := board.map_low.lerp(board.map_high,
			float(grid.get_height(hex)) / maxi(generator.level_count, 1))
	var region := data.get_region(spot.x, spot.y)
	if region <= 0 or region > generator.regions.size():
		return open
	match generator.regions[region - 1].ground:
		HexFeature.Ground.FOREST:
			return board.map_forest
		HexFeature.Ground.ROCK:
			return board.map_rock
		HexFeature.Ground.FIELD:
			return board.map_field
		HexFeature.Ground.SNOW:
			return board.map_snow
		HexFeature.Ground.LAVA:
			return board.map_lava
	return open
