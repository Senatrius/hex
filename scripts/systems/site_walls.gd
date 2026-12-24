class_name SiteWalls
extends RefCounted
## Builds settlement boundaries from imported modular meshes.
## Wall mesh convention: local +Z is the length axis, local +Y is up.
## Its pivot can be anywhere; the transform code uses the mesh AABB to place it.
## Post mesh convention: local +Y is up. Its X/Z proportions are preserved.

const EPSILON := 0.0001
const FAR_SEGMENTS := 5


## Returns a Node3D containing one wall MultiMesh and one post MultiMesh per
## settlement. The source Mesh resources (including their surface materials)
## are instanced directly; geometry and materials are not copied.
## With a `far_mesh`, FAR_SEGMENTS of it stand in for each edge's wall from
## `detail_distance` on. `items` gets every wall piece by hex, as
## MapGenerator.set_clearings() needs them (so roads open gates).
static func build(
		grid: HexGrid,
		sites: Array[MapSite],
		wall_mesh: Mesh,
		post_mesh: Mesh,
		height: float,
		thickness: float,
		drop: float,
		far_mesh: Mesh = null,
		detail_distance := 0.0,
		items := {}
) -> Node3D:
	var root := Node3D.new()
	root.name = "GeneratedSiteWalls"

	if grid == null:
		push_warning("SiteWalls: no HexGrid was supplied.")
		return root
	if wall_mesh == null and post_mesh == null:
		return root

	var wall_aabb := AABB()
	var wall_length := 0.0
	if wall_mesh != null:
		wall_aabb = wall_mesh.get_aabb()
		wall_length = wall_aabb.size.z
		if wall_mesh.get_surface_count() == 0 or wall_length <= EPSILON \
				or wall_aabb.size.x <= EPSILON or wall_aabb.size.y <= EPSILON:
			push_warning("SiteWalls: wall mesh needs visible geometry with non-zero X, Y and Z dimensions.")
			wall_mesh = null

	var post_aabb := AABB()
	if post_mesh != null:
		post_aabb = post_mesh.get_aabb()
		if post_mesh.get_surface_count() == 0 or post_aabb.size.x <= EPSILON \
				or post_aabb.size.y <= EPSILON or post_aabb.size.z <= EPSILON:
			push_warning("SiteWalls: post mesh needs visible geometry with non-zero X, Y and Z dimensions.")
			post_mesh = null

	if wall_mesh == null and post_mesh == null:
		return root

	for site in sites:
		if not site.is_settlement() or site.cells.is_empty():
			continue

		var inside: Dictionary[Vector2i, bool] = {}
		for hex: Vector2i in site.cells:
			inside[hex] = true

		var wall_transforms: Array[Transform3D] = []
		var wall_hexes: Array[Vector2i] = []
		var far_transforms: Array[Transform3D] = []
		var far_hexes: Array[Vector2i] = []
		# Include elevation in the key: a shared X/Z corner on two levels must
		# not silently overwrite one of the posts.
		var posts: Dictionary[Vector3i, Vector2] = {}

		for hex: Vector2i in site.cells:
			var level := maxi(grid.get_height(hex), 0)
			var centre_3d := grid.axial_to_world(hex)
			var centre := Vector2(centre_3d.x, centre_3d.z)
			var corners := grid.cell_outline(hex)

			for side in 6:
				if inside.has(hex + HexGrid.DIRECTIONS[side]):
					continue

				var a: Vector2 = corners[side]
				var b: Vector2 = corners[(side + 1) % 6]
				var inward := (centre - (a + b) * 0.5).normalized()

				if wall_mesh != null:
					_append_wall_edge(
							wall_transforms, grid, level, a, b, inward,
							wall_aabb, wall_length * height / wall_aabb.size.y, height, thickness, drop
					)
					while wall_hexes.size() < wall_transforms.size():
						wall_hexes.append(hex)
				if far_mesh != null and wall_mesh != null:
					_append_wall_edge(
							far_transforms, grid, level, a, b, inward, far_mesh.get_aabb(),
							a.distance_to(b) / FAR_SEGMENTS, height, thickness, drop
					)
					while far_hexes.size() < far_transforms.size():
						far_hexes.append(hex)

				if post_mesh != null:
					var edge_points: Array[Vector2] = [a, b]
					for point: Vector2 in edge_points:
						var key := Vector3i(
								roundi(point.x * 1000.0),
								roundi(point.y * 1000.0),
								level
						)
						posts[key] = point

		var post_transforms: Array[Transform3D] = []
		if post_mesh != null:
			for key: Vector3i in posts:
				_append_post(
						post_transforms, grid, key.z, posts[key], post_aabb,
							thickness * 1.6, height * 1.35 + drop, drop
				)

		if wall_transforms.is_empty() and post_transforms.is_empty():
			continue

		var site_node := Node3D.new()
		site_node.name = "Settlement_%d" % site.index
		root.add_child(site_node)

		if wall_mesh != null and not wall_transforms.is_empty():
			var walls := _make_multimesh_instance(wall_mesh, wall_transforms, "WallSegments")
			site_node.add_child(walls)
			_list_items(items, walls.multimesh, wall_transforms, wall_hexes)
			if not far_transforms.is_empty():
				var far := _make_multimesh_instance(far_mesh, far_transforms, "WallFar")
				site_node.add_child(far)
				_list_items(items, far.multimesh, far_transforms, far_hexes)
				walls.visibility_range_end = detail_distance
				far.visibility_range_begin = detail_distance
		if post_mesh != null and not post_transforms.is_empty():
			site_node.add_child(_make_multimesh_instance(
					post_mesh, post_transforms, "WallPosts"
			))

	return root


static func _list_items(items: Dictionary, multimesh: MultiMesh,
		transforms: Array[Transform3D], hexes: Array[Vector2i]) -> void:
	for i in transforms.size():
		if not items.has(hexes[i]):
			items[hexes[i]] = []
		items[hexes[i]].append([[multimesh] as Array[MultiMesh], i, transforms[i]])


## Adds repeated wall transforms along one exposed hex edge.
## The edge is offset inward by half the wall thickness, centring the wall on
## the boundary. Each segment is independently aligned to the local terrain
## slope so the bottom follows the wobbled terrain surface.
static func _append_wall_edge(
		transforms: Array[Transform3D],
		grid: HexGrid,
		level: int,
		a: Vector2,
		b: Vector2,
		inward: Vector2,
		wall_aabb: AABB,
		wall_length: float,
		height: float,
		thickness: float,
		drop: float
) -> void:
	var offset := inward * (thickness * 0.5)
	var edge_a := a + offset
	var edge_b := b + offset

	var base_a := Vector3(
			edge_a.x,
			grid.surface_y(edge_a, level) - drop,
			edge_a.y
	)
	var base_b := Vector3(
			edge_b.x,
			grid.surface_y(edge_b, level) - drop,
			edge_b.y
	)

	var total_length := base_a.distance_to(base_b)
	if total_length <= EPSILON:
		return

	# Round to the nearest count so a short remainder does not create a tiny
	# final segment. All pieces on this edge are scaled evenly to fit.
	var count := maxi(1, roundi(total_length / wall_length))
	var local_height := height + drop
	if local_height <= EPSILON or thickness <= EPSILON:
		return

	for i in count:
		var t0 := float(i) / float(count)
		var t1 := float(i + 1) / float(count)
		var p0 := edge_a.lerp(edge_b, t0)
		var p1 := edge_a.lerp(edge_b, t1)
		var start := Vector3(p0.x, grid.surface_y(p0, level) - drop, p0.y)
		var finish := Vector3(p1.x, grid.surface_y(p1, level) - drop, p1.y)
		var segment_vector := finish - start
		var segment_length := segment_vector.length()
		if segment_length <= EPSILON:
			continue

		var edge_direction := segment_vector / segment_length

		# Local +Z follows the boundary edge. A right-handed basis with +Y
		# pointing up therefore has local +X facing away from the settlement.
		# The wall mesh is centred on X, so this still places its thickness around
		# the edge after the inward half-thickness offset above.
		var z_axis := edge_direction
		var x_hint := -Vector3(inward.x, 0.0, inward.y)
		var x_axis := x_hint - z_axis * x_hint.dot(z_axis)
		if x_axis.length_squared() <= EPSILON:
			continue
		x_axis = x_axis.normalized()
		var y_axis := z_axis.cross(x_axis).normalized()

		# Protect against unexpected edge winding while keeping a right-handed
		# basis. The X direction is the wall's symmetric thickness axis.
		if y_axis.dot(Vector3.UP) < 0.0:
			x_axis = -x_axis
			y_axis = -y_axis

		var scale_x := thickness / wall_aabb.size.x
		var scale_y := local_height / wall_aabb.size.y
		var scale_z := segment_length / wall_aabb.size.z
		var basis := Basis(
				x_axis * scale_x,
				y_axis * scale_y,
				z_axis * scale_z
		)

		var midpoint := (start + finish) * 0.5
		# Centre the mesh's local X/Z bounds on the edge and put its local
		# bottom (AABB minimum Y) at the sampled terrain base.
		var local_anchor := Vector3(
				wall_aabb.position.x + wall_aabb.size.x * 0.5,
					wall_aabb.position.y,
				wall_aabb.position.z + wall_aabb.size.z * 0.5
		)
		var origin := midpoint - basis * local_anchor
		transforms.append(Transform3D(basis, origin))


## Adds a corner post transform. The post keeps its original X/Z proportions
## and is centred over its boundary vertex.
static func _append_post(
		transforms: Array[Transform3D],
		grid: HexGrid,
		level: int,
		point: Vector2,
		post_aabb: AABB,
		target_size: float,
		target_height: float,
		drop: float
) -> void:
	if target_size <= EPSILON or target_height <= EPSILON:
		return

	var native_width := maxf(post_aabb.size.x, post_aabb.size.z)
	if native_width <= EPSILON:
		return

	var xz_scale := target_size / native_width
	var y_scale := target_height / post_aabb.size.y
	var basis := Basis(
			Vector3.RIGHT * xz_scale,
			Vector3.UP * y_scale,
			Vector3(0.0, 0.0, 1.0) * xz_scale
	)

	var base_y := grid.surface_y(point, level) - drop
	var base_position := Vector3(point.x, base_y, point.y)
	var local_anchor := Vector3(
			post_aabb.position.x + post_aabb.size.x * 0.5,
			post_aabb.position.y,
			post_aabb.position.z + post_aabb.size.z * 0.5
	)
	var origin := base_position - basis * local_anchor
	transforms.append(Transform3D(basis, origin))


## Creates a MultiMeshInstance3D using the imported Mesh directly. This keeps
## every source surface and its material assignment intact.
static func _make_multimesh_instance(
		mesh: Mesh,
		transforms: Array[Transform3D],
		node_name: String
) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()

	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])

	# Supply the combined bounds for the transformed instances. This keeps
	# visibility/culling correct even though the instances are not at the
	# source mesh's original location.
	multimesh.custom_aabb = _combined_aabb(mesh.get_aabb(), transforms)

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	return instance


static func _combined_aabb(local_aabb: AABB, transforms: Array[Transform3D]) -> AABB:
	var first_transform := transforms[0]
	var first_point := first_transform * local_aabb.position
	var bounds := AABB(first_point, Vector3.ZERO)

	for transform_index in transforms.size():
		var xform := transforms[transform_index]
		for x in 2:
			for y in 2:
				for z in 2:
					var corner := local_aabb.position + Vector3(
							local_aabb.size.x * float(x),
							local_aabb.size.y * float(y),
							local_aabb.size.z * float(z)
					)
					bounds = bounds.expand(xform * corner)

	return bounds
