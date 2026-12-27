class_name SiteWalls
extends RefCounted
## Builds the walls round towns out of their WallStyle's meshes, following the
## ground, and the gates where roads come in.

const FAR_PIECES := 4


## A Node3D with every town's wall. `items` gets every piece by hex, as
## MapGenerator.set_clearings() needs them, so gates can take their place.
static func build(grid: HexGrid, sites: Array[MapSite], items: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Walls"
	for site in sites:
		var style := _style_of(site)
		if style != null:
			_build_wall(root, grid, site, style, items)
	return root


## Gates for `ways` ([hex outside, hex of the town] each) and, by hex, the
## stretch of wall each replaces (see MapGenerator.set_clearings()).
static func build_gates(grid: HexGrid, ways: Array[Array], site_at: Callable, cleared: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Gates"
	var by_style: Dictionary[WallStyle, Array] = {}
	for way in ways:
		var style := _style_of(site_at.call(way[1]))
		if style == null or style.gate == null:
			continue
		var side := HexGrid.DIRECTIONS.find(way[0] - way[1])
		var corners := grid.corners_2d(way[1])
		var a := corners[side]
		var b := corners[(side + 1) % 6]
		var scale := style.scale_for(grid.hex_size)
		var along := (b - a).normalized()
		var half := style.gate.get_aabb().size.z * scale * 0.5
		var middle := (a + b) * 0.5
		by_style.get_or_add(style, []).append(_piece_at(style.gate, grid, grid.get_height(way[1]),
				middle - along * half, middle + along * half, _middle(grid, way[1]), scale))
		var piece := style.piece.get_aabb().size.z * scale if style.piece != null else 0.0
		cleared.get_or_add(way[1], []).append([PackedVector2Array([middle]), maxf(half - piece * 0.4, half * 0.5)])
	for style in by_style:
		root.add_child(_instances(style.gate, by_style[style]))
	return root


static func _style_of(site: MapSite) -> WallStyle:
	return site.feature.town.wall if site != null and site.feature.town != null else null


static func _build_wall(root: Node3D, grid: HexGrid, site: MapSite, style: WallStyle, items: Dictionary) -> void:
	var scale := style.scale_for(grid.hex_size)
	var pieces: Array = []
	var far_pieces: Array = []
	var hexes: Array[Vector2i] = []
	var far_hexes: Array[Vector2i] = []
	# By corner and level: one on two levels needs a post on each.
	var posts: Dictionary[Vector3i, Transform3D] = {}
	for hex in site.cells:
		var level := grid.get_height(hex)
		var corners := grid.corners_2d(hex)
		var inside := _middle(grid, hex)
		for side in 6:
			if site.cells.has(hex + HexGrid.DIRECTIONS[side]):
				continue
			var a := corners[side]
			var b := corners[(side + 1) % 6]
			if style.piece != null:
				var count := maxi(roundi(a.distance_to(b) / (style.piece.get_aabb().size.z * scale)), 1)
				_append_side(pieces, hexes, style.piece, count, grid, hex, a, b, scale)
			if style.far_piece != null:
				var far_scale := style.height * grid.hex_size / style.far_piece.get_aabb().size.y
				_append_side(far_pieces, far_hexes, style.far_piece, FAR_PIECES, grid, hex, a, b, far_scale)
			if style.post != null:
				for corner: Vector2 in [a, b]:
					var out := corner - inside
					posts[Vector3i(roundi(corner.x * 1000.0), roundi(corner.y * 1000.0), level)] = Transform3D(
							Basis(Vector3.UP, atan2(-out.y, out.x)).scaled(Vector3.ONE * scale),
							Vector3(corner.x, grid.surface_y(corner, level), corner.y))
	if not pieces.is_empty():
		var near := _instances(style.piece, pieces)
		root.add_child(near)
		_list_items(items, near.multimesh, pieces, hexes)
		if not far_pieces.is_empty():
			var far := _instances(style.far_piece, far_pieces)
			root.add_child(far)
			_list_items(items, far.multimesh, far_pieces, far_hexes)
			near.visibility_range_end = style.detail_distance * grid.hex_size
			far.visibility_range_begin = near.visibility_range_end
	if not posts.is_empty():
		root.add_child(_instances(style.post, posts.values()))


## `count` pieces from `a` to `b`, one side of `hex`.
static func _append_side(pieces: Array, hexes: Array[Vector2i], mesh: Mesh, count: int, grid: HexGrid,
		hex: Vector2i, a: Vector2, b: Vector2, scale: float) -> void:
	for i in count:
		pieces.append(_piece_at(mesh, grid, grid.get_height(hex), a.lerp(b, float(i) / count),
				a.lerp(b, float(i + 1) / count), _middle(grid, hex), scale))
		hexes.append(hex)


## `mesh` from `a` to `b` on the ground at `level`, its outside away from
## `inside`: stretched to fit along the wall, `scale` the other ways.
static func _piece_at(mesh: Mesh, grid: HexGrid, level: int, a: Vector2, b: Vector2, inside: Vector2,
		scale: float) -> Transform3D:
	var from := Vector3(a.x, grid.surface_y(a, level), a.y)
	var to := Vector3(b.x, grid.surface_y(b, level), b.y)
	var along := to - from
	var out := Vector3.UP.cross(along).normalized()
	if out.dot(Vector3(inside.x - a.x, 0.0, inside.y - a.y)) > 0.0:
		along = -along
		out = -out
	var box := mesh.get_aabb()
	var basis := Basis(out * scale, Vector3.UP * scale, along / box.size.z)
	var foot := Vector3(0.0, box.position.y, box.get_center().z)
	return Transform3D(basis, (from + to) * 0.5 - basis * foot)


static func _middle(grid: HexGrid, hex: Vector2i) -> Vector2:
	var spot := grid.axial_to_world(hex)
	return Vector2(spot.x, spot.z)


static func _list_items(items: Dictionary, multimesh: MultiMesh, transforms: Array,
		hexes: Array[Vector2i]) -> void:
	for i in transforms.size():
		items.get_or_add(hexes[i], []).append([[multimesh] as Array[MultiMesh], i, transforms[i]])


static func _instances(mesh: Mesh, transforms: Array) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	return instance
