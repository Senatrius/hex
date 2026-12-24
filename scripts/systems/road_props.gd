class_name RoadProps
extends RefCounted
## Lays roadside props (RoadProp, listed on each region's RoadStyle) along the
## road's path. Where a prop goes depends only on the map position and the
## cell, so laying or tearing back road never shuffles props on the rest of
## it. Props stay inside their own road cell (towers can't stand there) and
## off ground that drops away from the road.

## How far (a part of hex_size) the ground beside the road may be above or
## below it for a prop to stand there.
const MAX_STEP := 0.12
const NOISE_SAMPLES := 2048


## A Node3D of MultiMeshes (one per mesh) with every prop along the road.
## `cells` from RoadMesh.cell_paths(); `style_of`
## gives each hex its RoadStyle; `allowed` says if a hex may have props at all
## (`func(spot: RoadSpot) -> bool`); `scale` is the road mesh's scale, which
## props share. Map space.
static func build(grid: HexGrid, cells: Array[RoadMesh.CellPaths], style_of: Callable,
		allowed: Callable, scale: float) -> Node3D:
	var placed := {}  # [mesh, cast_shadows, material] -> Array[Transform3D]
	var posts := {}  # [mesh, cast_shadows, material] -> {snapped position: Transform3D}
	var thresholds := {}  # RoadProp -> noise value below which it's there
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 4711
	var road_hexes := {}
	for entry in cells:
		road_hexes[entry.spot.hex] = true
	for entry: RoadMesh.CellPaths in cells:
		var spot := entry.spot
		# Plain road only: one way through, not the camp, not a deck.
		if entry.from == null or entry.paths.size() != 1 or spot.deck:
			continue
		if not allowed.call(spot):
			continue
		var style := style_of.call(spot.hex) as RoadStyle
		if style == null or style.props.is_empty():
			continue
		var path: Array = _road_stretch(entry.paths[0])
		if path.size() < 3:
			continue
		for prop_index in style.props.size():
			var prop: RoadProp = style.props[prop_index]
			if prop == null or prop.meshes.is_empty():
				continue
			if not thresholds.has(prop):
				thresholds[prop] = _threshold(noise, prop)
			for side: int in [1, -1]:
				if not _is_there(grid, noise, prop, prop_index, thresholds[prop], spot.hex, side):
					continue
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([spot.hex, spot.level, side, prop_index])
				if prop.layout == RoadProp.Layout.LINE:
					_line(grid, spot, path, prop, side, scale, rng, road_hexes, placed, posts)
				else:
					_scatter(grid, spot, path, prop, side, scale, rng, road_hexes, placed)
	for key: Array in posts:
		if not placed.has(key):
			placed[key] = []
		placed[key].append_array((posts[key] as Dictionary).values())
	var holder := Node3D.new()
	holder.name = "RoadProps"
	for key: Array in placed:
		var transforms: Array = placed[key]
		if transforms.is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = key[0]
		multimesh.instance_count = transforms.size()
		for i in transforms.size():
			multimesh.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = key[2]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[1] \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(instance)
	return holder


## The part of a piece's path that is plain road (no ladder or bridge), as
## points, the longest such run.
static func _road_stretch(path: Array) -> Array:
	var best: Array = []
	var run: Array = []
	for point: RoadMesh.PathPoint in path:
		if point.kind == RoadMesh.KIND_ROAD:
			run.append(point.position)
		else:
			if run.size() > best.size():
				best = run
			run = []
	return run if run.size() > best.size() else best


## The noise value under which `prop.chance` of the roadside has the prop
## (simplex noise isn't spread evenly, so this is measured).
static func _threshold(noise: FastNoiseLite, prop: RoadProp) -> float:
	if prop.chance <= 0.0:
		return -INF
	if prop.chance >= 1.0:
		return INF
	var values := PackedFloat32Array()
	values.resize(NOISE_SAMPLES)
	for i in NOISE_SAMPLES:
		values[i] = noise.get_noise_2d(float(i % 64) * 3.7, floorf(i / 64.0) * 3.7)
	values.sort()
	return values[int(prop.chance * (NOISE_SAMPLES - 1))]


## Whether `side` of the road on `hex` has `prop`.
static func _is_there(grid: HexGrid, noise: FastNoiseLite, prop: RoadProp, prop_index: int,
		threshold: float, hex: Vector2i, side: int) -> bool:
	var centre := grid.axial_to_world(hex) / (grid.hex_size * prop.clump_size)
	var shift := 97.0 * (prop_index + 1)
	var value := noise.get_noise_2d(centre.x + shift, centre.z)
	if prop.sides == RoadProp.Sides.ONE:
		# Another noise picks the side.
		var pick := noise.get_noise_2d(centre.x - shift, centre.z + 389.0)
		return value < threshold and (pick >= 0.0) == (side == 1)
	if side == -1:
		value = noise.get_noise_2d(centre.x + shift + 211.0, centre.z + 211.0)
	return value < threshold


## Where `side` (1 or -1) of the road is at path point `i`: `offset` out from
## the road, on the flat map.
static func _beside(path: Array, i: int, side: int, offset: float) -> Vector2:
	var a: Vector3 = path[maxi(i - 1, 0)]
	var b: Vector3 = path[mini(i + 1, path.size() - 1)]
	var along := Vector2(b.x - a.x, b.z - a.z).normalized()
	var p: Vector3 = path[i]
	return Vector2(p.x, p.z) + Vector2(-along.y, along.x) * offset * side


## Whether a prop may stand at `point` beside `spot`'s road (height `road_y`):
## nearest to this cell's centre or another road cell's (never where a tower
## could go; the drawn hex outlines wobble, so their edges aren't used), on
## ground about level with the road. Returns the ground height there, or NAN.
static func _ground(grid: HexGrid, spot: RoadSpot, point: Vector2, road_y: float,
		road_hexes: Dictionary) -> float:
	var nearest := spot.hex
	var best := point.distance_squared_to(_centre(grid, spot.hex))
	for direction in HexGrid.DIRECTIONS:
		var other: Vector2i = spot.hex + direction
		var distance := point.distance_squared_to(_centre(grid, other))
		if distance < best - 0.000001:
			best = distance
			nearest = other
	if nearest != spot.hex and not road_hexes.has(nearest):
		return NAN
	var y := grid.surface_y(point, spot.level)
	if absf(y - road_y) > MAX_STEP * grid.hex_size:
		return NAN
	return y


static func _scatter(grid: HexGrid, spot: RoadSpot, path: Array, prop: RoadProp, side: int,
		scale: float, rng: RandomNumberGenerator, road_hexes: Dictionary, placed: Dictionary) -> void:
	var count := rng.randi_range(prop.min_count, maxi(prop.min_count, prop.max_count))
	for n in count:
		var i := rng.randi_range(1, path.size() - 2)
		var offset := (prop.side_offset + rng.randf() * prop.side_jitter) * grid.hex_size
		var point := _beside(path, i, side, offset)
		var mesh: Mesh = prop.meshes[rng.randi() % prop.meshes.size()]
		var size := scale * rng.randf_range(prop.min_scale, prop.max_scale)
		var turn := rng.randf() * TAU
		var y := _ground(grid, spot, point, (path[i] as Vector3).y, road_hexes)
		if is_nan(y) or mesh == null:
			continue
		var basis := Basis.IDENTITY
		if prop.random_turn:
			basis = Basis(Vector3.UP, turn)
		_add(placed, [mesh, prop.cast_shadows, prop.material],
				Transform3D(basis.scaled(Vector3.ONE * size), Vector3(point.x, y, point.y)))


## A fence along `side` of the cell's road: the line beside the road split
## into whole segments, each a mesh stretched to fit, with posts at the joints
## (shared with the next cell's fence, so runs join up).
static func _line(grid: HexGrid, spot: RoadSpot, path: Array, prop: RoadProp, side: int,
		scale: float, rng: RandomNumberGenerator, road_hexes: Dictionary, placed: Dictionary,
		posts: Dictionary) -> void:
	var offset := prop.side_offset * grid.hex_size
	# The line beside the road, without the loops the inside of a tight bend
	# would make.
	var line := PackedVector3Array()
	var heights := PackedFloat32Array()
	for i in path.size():
		var flat := _beside(path, i, side, offset)
		var point := Vector3(flat.x, (path[i] as Vector3).y, flat.y)
		if not line.is_empty():
			var a: Vector3 = path[maxi(i - 1, 0)]
			var b: Vector3 = path[mini(i + 1, path.size() - 1)]
			if (point - line[line.size() - 1]).dot(b - a) <= 0.0:
				continue
		line.append(point)
		heights.append((path[i] as Vector3).y)
	if line.size() < 2:
		return
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		var step := Vector2(line[i].x - line[i - 1].x, line[i].z - line[i - 1].z).length()
		lengths.append(lengths[i - 1] + step)
	var total := lengths[lengths.size() - 1]
	var unit := _length_along(prop.meshes[0], prop.segment_axis) * scale
	if unit <= 0.0 or total <= 0.0:
		return
	var count := maxi(roundi(total / unit), 1)
	# Joints, at the ground beside the road (NAN where nothing may stand).
	var joints: Array[Vector3] = []
	var j := 0
	for n in count + 1:
		var at := total * n / count
		while j < lengths.size() - 2 and lengths[j + 1] < at:
			j += 1
		var t := clampf((at - lengths[j]) / maxf(lengths[j + 1] - lengths[j], 0.0001), 0.0, 1.0)
		var p := line[j].lerp(line[j + 1], t)
		var road_y := lerpf(heights[j], heights[j + 1], t)
		var y := _ground(grid, spot, Vector2(p.x, p.z), road_y, road_hexes)
		joints.append(Vector3(p.x, y, p.z))
	for n in count:
		var a := joints[n]
		var b := joints[n + 1]
		var mesh: Mesh = prop.meshes[rng.randi() % prop.meshes.size()]
		var size := scale * rng.randf_range(prop.min_scale, prop.max_scale)
		if is_nan(a.y) or is_nan(b.y) or mesh == null:
			continue
		_add(placed, [mesh, prop.cast_shadows, prop.material], _segment(mesh, prop.segment_axis, a, b, size))
		if prop.post_mesh != null:
			for p: Vector3 in [a, b]:
				var key := [prop.post_mesh, prop.cast_shadows, prop.material]
				if not posts.has(key):
					posts[key] = {}
				var snapped := Vector3i((p / (grid.hex_size * 0.01)).round())
				posts[key][snapped] = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale), p)


## A segment mesh from `a` to `b`: its length axis along the line between
## them (stretched to fit), upright, `size` across and up.
static func _segment(mesh: Mesh, axis: RoadProp.Axis, a: Vector3, b: Vector3,
		size: float) -> Transform3D:
	var along := b - a
	var length := along.length()
	var dir := along / length
	var up := (Vector3.UP - dir * dir.dot(Vector3.UP)).normalized()
	var aabb := mesh.get_aabb()
	var stretch := length / _length_along(mesh, axis)
	var basis: Basis
	var middle: float
	if axis == RoadProp.Axis.X:
		basis = Basis(dir * stretch, up * size, dir.cross(up) * size)
		middle = aabb.get_center().x
	else:
		basis = Basis(up.cross(dir) * size, up * size, dir * stretch)
		middle = aabb.get_center().z
	return Transform3D(basis, (a + b) * 0.5 - dir * middle * stretch)


static func _centre(grid: HexGrid, hex: Vector2i) -> Vector2:
	var centre := grid.axial_to_world(hex)
	return Vector2(centre.x, centre.z)


static func _length_along(mesh: Mesh, axis: RoadProp.Axis) -> float:
	if mesh == null:
		return 0.0
	var size := mesh.get_aabb().size
	return size.x if axis == RoadProp.Axis.X else size.z


static func _add(placed: Dictionary, key: Array, transform: Transform3D) -> void:
	if not placed.has(key):
		placed[key] = []
	placed[key].append(transform)
