class_name SiteWalls
extends RefCounted
## A placeholder look for settlements: a wall along the outside of the site's
## hexes, with a post at every corner, on top of the terrain. Treasures get no
## wall.


## Builds the walls of every settlement in `sites`, in map space. Sizes are in
## world units: `height` above the ground, `thickness` inwards from the hex
## borders, and `drop` below the ground (so walls on slopes don't float).
static func build(grid: HexGrid, sites: Array[MapSite], height: float, thickness: float,
		drop: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for site in sites:
		if not site.is_settlement():
			continue
		var inside: Dictionary[Vector2i, bool] = {}
		for hex in site.cells:
			inside[hex] = true
		var posts: Dictionary[Vector2i, Vector3] = {}
		for hex in site.cells:
			var level := maxi(grid.get_height(hex), 0)
			var centre_3d := grid.axial_to_world(hex)
			var centre := Vector2(centre_3d.x, centre_3d.z)
			var corners := grid.cell_outline(hex)
			for k in 6:
				if inside.has(hex + HexGrid.DIRECTIONS[k]):
					continue
				var a := corners[k]
				var b := corners[(k + 1) % 6]
				var inward := (centre - (a + b) * 0.5).normalized()
				_add_wall(vertices, normals, grid, level, a, b, inward, height, thickness, drop)
				for point in [a, b]:
					var key := Vector2i(roundi(point.x * 100.0), roundi(point.y * 100.0))
					posts[key] = Vector3(point.x, float(level), point.y)
		for post: Vector3 in posts.values():
			_add_post(vertices, normals, grid, int(post.y), Vector2(post.x, post.z),
					thickness * 1.6, height * 1.35, drop)
	var mesh := ArrayMesh.new()
	if vertices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One wall piece along a hex edge a-b: outer face, inner face and top.
static func _add_wall(vertices: PackedVector3Array, normals: PackedVector3Array, grid: HexGrid,
		level: int, a: Vector2, b: Vector2, inward: Vector2, height: float, thickness: float,
		drop: float) -> void:
	var inner_a := a + inward * thickness
	var inner_b := b + inward * thickness
	var out := Vector3(-inward.x, 0.0, -inward.y)
	_add_quad(vertices, normals, out,
			_at(grid, a, level, -drop), _at(grid, b, level, -drop),
			_at(grid, b, level, height), _at(grid, a, level, height))
	_add_quad(vertices, normals, -out,
			_at(grid, inner_a, level, -drop), _at(grid, inner_b, level, -drop),
			_at(grid, inner_b, level, height), _at(grid, inner_a, level, height))
	_add_quad(vertices, normals, Vector3.UP,
			_at(grid, a, level, height), _at(grid, b, level, height),
			_at(grid, inner_b, level, height), _at(grid, inner_a, level, height))


## A square post of side `size` centred on `point`: four sides and a top.
static func _add_post(vertices: PackedVector3Array, normals: PackedVector3Array, grid: HexGrid,
		level: int, point: Vector2, size: float, height: float, drop: float) -> void:
	var half := size * 0.5
	var base := grid.surface_y(point, level)
	var low := base - drop
	var high := base + height
	var corners: Array[Vector2] = [Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half)]
	for i in 4:
		var c0 := point + corners[i]
		var c1 := point + corners[(i + 1) % 4]
		var side := (corners[i] + corners[(i + 1) % 4]) * 0.5
		_add_quad(vertices, normals, Vector3(side.x, 0.0, side.y).normalized(),
				Vector3(c0.x, low, c0.y), Vector3(c1.x, low, c1.y),
				Vector3(c1.x, high, c1.y), Vector3(c0.x, high, c0.y))
	var top: Array[Vector3] = []
	for corner: Vector2 in corners:
		top.append(Vector3(point.x + corner.x, high, point.y + corner.y))
	_add_quad(vertices, normals, Vector3.UP, top[0], top[1], top[2], top[3])


static func _at(grid: HexGrid, point: Vector2, level: int, above: float) -> Vector3:
	return Vector3(point.x, grid.surface_y(point, level) + above, point.y)


## Two triangles, wound to face `facing` (Godot's front faces wind clockwise).
static func _add_quad(vertices: PackedVector3Array, normals: PackedVector3Array,
		facing: Vector3, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for tri in [[a, b, c], [a, c, d]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		# The cross product of a clockwise front face points away from its front.
		if (p1 - p0).cross(p2 - p0).dot(facing) > 0.0:
			var swap := p1
			p1 = p2
			p2 = swap
		vertices.append(p0)
		vertices.append(p1)
		vertices.append(p2)
		for i in 3:
			normals.append(facing)
