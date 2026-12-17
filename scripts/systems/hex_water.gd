class_name HexWater
extends RefCounted
## The water surface: a sheet over every water hex (level 0) and every hex
## next to one, so it reaches under the shore and the shoreline forms where it
## meets the terrain. The sheet follows the terrain's outline, so it ends where
## the land does at the map's edge:
## - flat style: whole hexes with wobbled corners, and a side (skirt) down to
##   the sea floor along the map's edge, like the terrain's walls there;
## - terraced style: hex cores, the bridges between them and the corner
##   triangles, wobbled like the terrain (which has no sides).
## Every piece is cut into small triangles so the water shader's waves have
## points to move. The sheet is at y = 0 in its node; put the node at the
## water height.
##
## For the water shader: UV is the map-space X/Z position in hex sizes, UV2.x
## the distance to the nearest shore (an edge between a water hex and a land
## hex) in hex sizes, and UV2.y is 1 on the bottom of the skirt, which the
## waves leave alone.

## The shore distance (in hex sizes) of points with no shore in reach.
const NO_SHORE := 2.0


## Builds the water of these hexes (one chunk's). Each triangle of the outline
## is split into subdivisions^2 smaller ones. `depth` is how far below the
## surface the sea floor is (for the skirt). Neighbouring hexes' pieces share
## their edges exactly, so the sheet has no seams or overlaps.
static func build_chunk(grid: HexGrid, hexes: Array, subdivisions: int,
		style: HexTerrain.Style, terraced: bool, depth: float) -> ArrayMesh:
	var sheet := Sheet.new(grid, maxi(subdivisions, 1))
	if terraced:
		sheet.style = style
	for hex: Vector2i in hexes:
		if not _is_wet(grid, hex):
			continue
		if grid.shape != null:
			sheet.shore = HexShape.Shore.new(grid, hex)
		else:
			sheet.shore_edges = _shore_edges(grid, hex)
		if terraced:
			_add_terraced(sheet, hex, style)
		else:
			_add_flat(sheet, hex, depth)
	return sheet.to_mesh()


static func _add_flat(sheet: Sheet, hex: Vector2i, depth: float) -> void:
	var grid := sheet.grid
	var centre := _centre(grid, hex)
	var corners := grid.corners_2d(hex)
	for k in 6:
		var a := corners[k]
		var b := corners[(k + 1) % 6]
		sheet.add_triangle(centre, a, b)
		if not grid.has_hex(hex + HexGrid.DIRECTIONS[k]):
			sheet.add_skirt(a, b, depth)


static func _add_terraced(sheet: Sheet, hex: Vector2i, style: HexTerrain.Style) -> void:
	var grid := sheet.grid
	var centre := _centre(grid, hex)
	var core := _core(grid, hex, style)
	for k in 6:
		sheet.add_triangle(centre, core[k], core[(k + 1) % 6])
	# Bridges and corners as HexTerraces owns them: bridges in directions
	# 0-2, corners between directions 0-1 and 1-2.
	for d in 3:
		var other := hex + HexGrid.DIRECTIONS[d]
		if not grid.has_hex(other) or not _is_wet(grid, other):
			continue
		var far := _core(grid, other, style)
		# Edge d of this core faces edge d + 3 of the other's.
		sheet.add_quad(core[d], core[(d + 1) % 6], far[(d + 3) % 6], far[(d + 4) % 6])
	for d in 2:
		var a := hex + HexGrid.DIRECTIONS[d]
		var b := hex + HexGrid.DIRECTIONS[d + 1]
		if not grid.has_hex(a) or not grid.has_hex(b) or not _is_wet(grid, a) \
				or not _is_wet(grid, b):
			continue
		# Where this hex, a and b meet: core corner d + 1 here, and the
		# matching core corners of a and b.
		sheet.add_triangle(core[d + 1], _core(grid, a, style)[(d + 3) % 6],
				_core(grid, b, style)[(d + 5) % 6])


static func _centre(grid: HexGrid, hex: Vector2i) -> Vector2:
	var centre := grid.axial_to_world(hex)
	return Vector2(centre.x, centre.z)


## A hex's flat core, as HexTerraces.Builder.core_corners() makes it.
static func _core(grid: HexGrid, hex: Vector2i, style: HexTerrain.Style) -> PackedVector2Array:
	var centre := _centre(grid, hex)
	var corners := grid.corners_2d(hex)
	for k in 6:
		corners[k] = centre + (corners[k] - centre) * style.core_size
	return corners


## Water hexes and their neighbours.
static func _is_wet(grid: HexGrid, hex: Vector2i) -> bool:
	if grid.get_height(hex) == 0:
		return true
	for direction in HexGrid.DIRECTIONS:
		if grid.get_height(hex + direction) == 0:
			return true
	return false


## The shore edges (as the terrain's hexes show them) of this hex and its
## neighbours: every edge between a water hex and a land hex. Flat pairs of
## points.
static func _shore_edges(grid: HexGrid, hex: Vector2i) -> PackedVector2Array:
	var edges := PackedVector2Array()
	var around: Array[Vector2i] = [hex]
	for direction in HexGrid.DIRECTIONS:
		around.append(hex + direction)
	for water_hex in around:
		if grid.get_height(water_hex) != 0:
			continue
		for k in 6:
			if grid.get_height(water_hex + HexGrid.DIRECTIONS[k]) > 0:
				edges.append(grid.corner_2d(water_hex, k))
				edges.append(grid.corner_2d(water_hex, (k + 1) % 6))
	return edges


## Collects the triangles of one chunk's water.
class Sheet:
	var grid: HexGrid
	var steps: int
	## Set for the terraced style: points are wobbled like its terrain.
	var style: HexTerrain.Style
	## Shore edges near the hex being added (see HexWater._shore_edges()).
	var shore_edges := PackedVector2Array()
	## The smooth style's shore around the hex being added.
	var shore: HexShape.Shore
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()

	func _init(p_grid: HexGrid, p_steps: int) -> void:
		grid = p_grid
		steps = p_steps

	## Triangle a, b, c (map-space X/Z) cut into steps^2 triangles.
	func add_triangle(a: Vector2, b: Vector2, c: Vector2) -> void:
		var at := func(i: int, j: int) -> Vector2:
			return a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
		for i in steps:
			for j in steps - i:
				_add_up(at.call(i, j), at.call(i + 1, j), at.call(i, j + 1))
				if j < steps - i - 1:
					_add_up(at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1))

	## Quad a, b, c, d (in order around it).
	func add_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
		add_triangle(a, b, c)
		add_triangle(a, c, d)

	## A side from edge a-b down to `depth` below the surface, facing out of
	## the map (a to b runs counter-clockwise around the hex, seen from above).
	func add_skirt(a: Vector2, b: Vector2, depth: float) -> void:
		var top_a := Vector3(a.x, 0.0, a.y)
		var top_b := Vector3(b.x, 0.0, b.y)
		var bottom_a := top_a + Vector3.DOWN * depth
		var bottom_b := top_b + Vector3.DOWN * depth
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var p0 := top_a.lerp(top_b, t0)
			var p1 := top_a.lerp(top_b, t1)
			var q0 := bottom_a.lerp(bottom_b, t0)
			var q1 := bottom_a.lerp(bottom_b, t1)
			_add_facing(p0, p1, q1, a, b)
			_add_facing(p0, q1, q0, a, b)

	func to_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if vertices.is_empty():
			return mesh
		var tangents := PackedFloat32Array()
		tangents.resize(vertices.size() * 4)
		for i in vertices.size():
			tangents[i * 4] = 1.0
			tangents[i * 4 + 3] = 1.0
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

	func _add_up(a: Vector2, b: Vector2, c: Vector2) -> void:
		# Godot's front faces wind clockwise seen from the front: from above
		# here. Wound before wobbling, as the terrain is.
		if (b - a).cross(c - a) < 0.0:
			var swap := b
			b = c
			c = swap
		for point in [a, b, c]:
			var placed: Vector2 = HexTerraces.wobble(style, point) if style != null else point
			_add_vertex(Vector3(placed.x, 0.0, placed.y), Vector3.UP)

	## A skirt triangle, wound to face away from the hex (to the right of a-b).
	func _add_facing(p: Vector3, q: Vector3, r: Vector3, a: Vector2, b: Vector2) -> void:
		var edge := b - a
		var outward := Vector3(edge.y, 0.0, -edge.x).normalized()
		if (q - p).cross(r - p).dot(outward) > 0.0:
			var swap := q
			q = r
			r = swap
		for point in [p, q, r]:
			_add_vertex(point, outward)

	func _add_vertex(position: Vector3, normal: Vector3) -> void:
		var point := Vector2(position.x, position.z)
		vertices.append(position)
		normals.append(normal)
		uvs.append(point / grid.hex_size)
		# Skirt bottoms are below the surface.
		uv2s.append(Vector2(_shore_distance(point) / grid.hex_size,
				1.0 if position.y < 0.0 else 0.0))

	func _shore_distance(point: Vector2) -> float:
		if grid.shape != null:
			# The smooth style's shore isn't the hex edges.
			return shore.distance(point)
		var nearest := NO_SHORE * grid.hex_size
		for i in range(0, shore_edges.size(), 2):
			var on_edge := Geometry2D.get_closest_point_to_segment(point, shore_edges[i],
					shore_edges[i + 1])
			nearest = minf(nearest, point.distance_to(on_edge))
		return nearest
