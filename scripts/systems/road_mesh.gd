class_name RoadMesh
extends RefCounted

const LEVEL_SHARE := 0.7


const OVERPASS_CLEARANCE := 0.3


const KIND_ROAD := 0
const KIND_BRIDGE := 1
const KIND_LADDER := 2
const CURVE_STEPS := 24
const STRAIGHT_STEPS := 8
const MIDDLE := 20


static func ground(grid: HexGrid, hex: Vector2i) -> RoadSpot:
	var spot := RoadSpot.new()
	spot.hex = hex
	spot.level = maxi(grid.get_height(hex), 0)
	return spot


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var center := grid.axial_to_world(hex)
	return Vector2(center.x, center.z)


class PathPoint:
	var position: Vector3
	var kind := KIND_ROAD

	func _init(p_position: Vector3, p_kind: int) -> void:
		position = p_position
		kind = p_kind


static func piece(grid: HexGrid, spot: RoadSpot, from: RoadSpot, to: RoadSpot, bend: float,
		end: Vector2 = Vector2.INF) -> Array[PathPoint]:
	var centre := _flat(grid, spot.hex)
	var start := (centre + _flat(grid, from.hex)) * 0.5 if from != null else centre
	var finish := end
	if finish == Vector2.INF:
		finish = (centre + _flat(grid, to.hex)) * 0.5 if to != null else centre
	var flat: Array[Vector2] = []
	var in_corner := centre + (start - centre) * bend
	var out_corner := centre + (finish - centre) * bend
	for i in STRAIGHT_STEPS:
		flat.append(start.lerp(in_corner, float(i) / STRAIGHT_STEPS))
	for i in CURVE_STEPS + 1:
		var t := float(i) / CURVE_STEPS
		var a := in_corner.lerp(centre, t)
		var b := centre.lerp(out_corner, t)
		flat.append(a.lerp(b, t))
	for i in range(1, STRAIGHT_STEPS + 1):
		flat.append(out_corner.lerp(finish, float(i) / STRAIGHT_STEPS))
	var core_end := LEVEL_SHARE * 0.5
	var points: Array[PathPoint] = []
	for i in flat.size():
		var p := flat[i]
		var other := from if i < MIDDLE else to
		var blend := 0.0
		if other != null:
			var towards := _flat(grid, other.hex) - centre
			var s := (p - centre).dot(towards) / towards.length_squared()
			blend = clampf((s - core_end) / (1.0 - 2.0 * core_end), 0.0, 0.5)
			var rise := other.height(grid, p) - spot.height(grid, p)
			if rise > 0.001:
				blend *= 2.0
			elif rise < -0.001:
				blend = 0.0
			blend = smoothstep(0.0, 1.0, blend)
		var height := spot.height(grid, p)
		var kind := KIND_ROAD
		if other != null and blend > 0.0:
			height = lerpf(height, other.height(grid, p), blend)
			if spot.deck or other.deck:
				kind = KIND_BRIDGE
			elif absi(spot.level - other.level) >= grid.cliff_levels:
				kind = KIND_LADDER
		elif spot.deck:
			kind = KIND_BRIDGE
		points.append(PathPoint.new(Vector3(p.x, height, p.y), kind))
	return points


static func cached_piece(cache: Dictionary, grid: HexGrid, spot: RoadSpot, from: RoadSpot,
		to: RoadSpot, bend: float, end: Vector2 = Vector2.INF) -> Array[PathPoint]:
	var key := [_spot_key(spot), _spot_key(from), _spot_key(to), end, bend]
	var path: Array[PathPoint] = cache.get(key, [] as Array[PathPoint])
	if path.is_empty():
		path = piece(grid, spot, from, to, bend, end)
		cache[key] = path
	return path


static func _spot_key(spot: RoadSpot) -> Array:
	if spot == null:
		return []
	return [spot.hex, spot.level, spot.deck, spot.deck_y]


static func piece_middle(points: Array[PathPoint]) -> Vector3:
	return points[MIDDLE].position


class CellPaths:
	var spot: RoadSpot
	var from: RoadSpot
	var paths: Array = []
	var open_ends: Array[bool] = []


static func cell_paths(grid: HexGrid, segments: Array, stubs: Array, bend: float,
		cache: Dictionary = {}) -> Array[CellPaths]:
	var before: Dictionary[RoadSpot, RoadSpot] = {}
	var after: Dictionary[RoadSpot, Array] = {}
	var spots: Array[RoadSpot] = []
	var seen: Dictionary[RoadSpot, bool] = {}
	for segment: Array in segments:
		var from: RoadSpot = segment[0]
		var to: RoadSpot = segment[1]
		before[to] = from
		if not after.has(from):
			after[from] = []
		after[from].append(segment)
		for spot: RoadSpot in [from, to]:
			if not seen.has(spot):
				seen[spot] = true
				spots.append(spot)
	var ends: Dictionary[RoadSpot, Array] = {}
	for stub: Array in stubs:
		var spot: RoadSpot = stub[0]
		if not ends.has(spot):
			ends[spot] = []
		ends[spot].append(stub)
		if not seen.has(spot):
			seen[spot] = true
			spots.append(spot)
	var result: Array[CellPaths] = []
	for spot in spots:
		var entry := CellPaths.new()
		entry.spot = spot
		entry.from = before.get(spot)
		for segment: Array in after.get(spot, []):
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, segment[1], bend))
			entry.open_ends.append(false)
		for stub: Array in ends.get(spot, []):
			var direction: int = stub[1]
			var to_border: bool = stub.size() > 2 and stub[2]
			var centre := _flat(grid, spot.hex)
			var next := _flat(grid, spot.hex + HexGrid.DIRECTIONS[direction])
			var reach := 0.5 if to_border else minf(LEVEL_SHARE * 0.5, 0.42)
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, null, bend,
					centre.lerp(next, reach)))
			entry.open_ends.append(true)
		if entry.paths.is_empty() and entry.from != null:
			entry.paths.append(cached_piece(cache, grid, spot, entry.from, null, bend))
			entry.open_ends.append(true)
		result.append(entry)
	return result


static func build_tiled(grid: HexGrid, segments: Array, stubs: Array, style: RoadStyle,
		bend: float, width: float, lift: float) -> ArrayMesh:
	return tile_cells(grid, cell_paths(grid, segments, stubs, bend), style, width, lift)


static func tile_cells(grid: HexGrid, cells: Array[CellPaths], style: RoadStyle, width: float,
		lift: float) -> ArrayMesh:
	var surfaces := {}
	var painted := PaintedStrip.new()
	for entry in cells:
		for n in entry.paths.size():
			_tile_path(entry.paths[n], style, width, lift + n * 0.002 * grid.hex_size, surfaces,
					painted, grid.surface_y(_flat(grid, entry.spot.hex), entry.spot.level),
					entry.open_ends[n])
	var mesh := ArrayMesh.new()
	painted.add_to(mesh, style)
	for key: Array in surfaces:
		var surface: Dictionary = surfaces[key]
		if (surface.indices as PackedInt32Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = surface.vertices
		arrays[Mesh.ARRAY_NORMAL] = surface.normals
		if not (surface.uvs as PackedVector2Array).is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
		arrays[Mesh.ARRAY_INDEX] = surface.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var source: Mesh = key[0]
		mesh.surface_set_material(mesh.get_surface_count() - 1, source.surface_get_material(key[1]))
	return mesh


static func _tile_path(path: Array[PathPoint], style: RoadStyle, width: float, lift: float,
		surfaces: Dictionary, painted: PaintedStrip, ground: float, open_end: bool) -> void:
	var start := 0
	while start < path.size() - 1:
		var kind := _step_kind(path, start)
		var stop := start + 1
		while stop < path.size() - 1 and _step_kind(path, stop) == kind:
			stop += 1
		var line := PackedVector3Array()
		for i in range(start, stop + 1):
			var point := path[i].position + Vector3.UP * lift
			if line.is_empty() or line[-1].distance_squared_to(point) > 1e-10:
				line.append(point)
		match kind:
			KIND_ROAD:
				painted.add_line(line, width, ground + lift, open_end and stop == path.size() - 1)
			KIND_BRIDGE:
				_tile_line(line, style.bridge, width * style.bridge_width, surfaces)
			KIND_LADDER:
				_tile_line(line, style.ladder, width, surfaces)
		start = stop


class PaintedStrip:
	const END_FADE := 0.8
	## How long one copy of a road's drawing is, in road widths.
	const DRAWING_LENGTH := 2.1
	const BANK_SLOPE := 0.45

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var bank := SurfaceTool.new()
	var has_bank := false

	func _init() -> void:
		bank.begin(Mesh.PRIMITIVE_TRIANGLES)

	func add_line(line: PackedVector3Array, width: float, ground: float, fades: bool) -> void:
		var points := _simplified(line)
		if points.size() < 2:
			return
		if fades:
			var last := points[-1]
			var before := points[-2]
			var length := before.distance_to(last)
			if length > END_FADE * width:
				points.insert(points.size() - 1, last.lerp(before, END_FADE * width / length))
		var first := vertices.size()
		var sides := PackedVector3Array()
		var lengths := PackedFloat32Array([0.0])
		for i in range(1, points.size()):
			lengths.append(lengths[-1] + points[i - 1].distance_to(points[i]))
		var copies := maxf(roundf(lengths[-1] / (width * DRAWING_LENGTH)), 1.0)
		for i in points.size():
			var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var side := Vector3(-along.z, 0.0, along.x).normalized() * width * 0.5
			sides.append(side)
			var alpha := 0.0 if fades and i == points.size() - 1 else 1.0
			var up := side.cross(along).normalized()
			for x: float in [-1.0, 1.0]:
				vertices.append(points[i] + side * x)
				normals.append(up if up.y > 0.0 else -up)
				tangents.append_array([along.x, along.y, along.z, 1.0])
				uvs.append(Vector2(x, lengths[i] / lengths[-1] * copies))
				colors.append(Color(1.0, 1.0, 1.0, alpha))
		for i in points.size() - 1:
			var a := first + i * 2
			for corner: int in [a, a + 2, a + 1, a + 1, a + 2, a + 3]:
				indices.append(corner)
			_add_bank(points[i], points[i + 1], sides[i], sides[i + 1], ground)

	func _add_bank(a: Vector3, b: Vector3, side_a: Vector3, side_b: Vector3, ground: float) -> void:
		var rise_a := a.y - ground
		var rise_b := b.y - ground
		if maxf(rise_a, rise_b) < 0.01:
			return
		has_bank = true
		var under := Vector3.DOWN * 0.01
		_quad(a - side_a + under, b - side_b + under, a + side_a + under, b + side_b + under)
		for sign: float in [-1.0, 1.0]:
			var foot_a := a + side_a * sign + side_a.normalized() * sign * rise_a * BANK_SLOPE
			var foot_b := b + side_b * sign + side_b.normalized() * sign * rise_b * BANK_SLOPE
			foot_a.y = ground - 0.1
			foot_b.y = ground - 0.1
			if sign < 0.0:
				_quad(foot_a, foot_b, a + side_a * sign + under, b + side_b * sign + under)
			else:
				_quad(a + side_a * sign + under, b + side_b * sign + under, foot_a, foot_b)

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 1e-12:
			normal = (d - b).cross(b - a)
		normal = normal.normalized()
		for point: Vector3 in [a, b, c, c, b, d]:
			bank.set_normal(normal)
			bank.add_vertex(point)

	static func _simplified(line: PackedVector3Array) -> PackedVector3Array:
		var kept := PackedVector3Array()
		for i in line.size():
			if i > 0 and i < line.size() - 1 \
					and kept[-1].direction_to(line[i]).dot(line[i].direction_to(line[i + 1])) > 0.9995:
				continue
			kept.append(line[i])
		return kept

	func add_to(mesh: ArrayMesh, style: RoadStyle) -> void:
		if indices.is_empty():
			return
		if has_bank:
			bank.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, style.bank_material)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		for material in style.painted:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, material)


static func _step_kind(path: Array[PathPoint], i: int) -> int:
	return path[i + 1].kind if path[i].kind == KIND_ROAD else path[i].kind


static func _tile_line(line: PackedVector3Array, mesh: Mesh, width: float,
		surfaces: Dictionary) -> void:
	if line.size() < 2:
		return
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		lengths.append(lengths[-1] + line[i - 1].distance_to(line[i]))
	var total := lengths[-1]
	if total < 1e-4:
		return
	var tangents := PackedVector3Array()
	for i in line.size():
		var back := line[maxi(i - 1, 0)]
		var ahead := line[mini(i + 1, line.size() - 1)]
		var tangent := (ahead - back).normalized()
		tangents.append(tangent if tangent != Vector3.ZERO else (tangents[-1] if i > 0 else Vector3.FORWARD))
	var box := mesh.get_aabb()
	var scale := width / maxf(box.size.x, 1e-4)
	var copies := maxi(roundi(total / maxf(box.size.z * scale, 1e-4)), 1)
	var along := total / copies
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] \
				if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var source_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] \
				if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] \
				if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if source_indices.is_empty():
			for i in source_vertices.size():
				source_indices.append(i)
		var key := [mesh, s]
		if not surfaces.has(key):
			surfaces[key] = {vertices = PackedVector3Array(), normals = PackedVector3Array(),
					uvs = PackedVector2Array(), indices = PackedInt32Array()}
		var surface: Dictionary = surfaces[key]
		var vertices: PackedVector3Array = surface.vertices
		var normals: PackedVector3Array = surface.normals
		var uvs: PackedVector2Array = surface.uvs
		var indices: PackedInt32Array = surface.indices
		for copy in copies:
			var first := vertices.size()
			for v in source_vertices.size():
				var local := source_vertices[v]
				var u := clampf((local.z - box.position.z) / maxf(box.size.z, 1e-4), 0.0, 1.0)
				var frame := _frame_at(line, lengths, tangents, (copy + u) * along)
				var origin: Vector3 = frame[0]
				var side: Vector3 = frame[1]
				var up: Vector3 = frame[2]
				var forward: Vector3 = frame[3]
				vertices.append(origin + side * (local.x * scale) + up * (local.y * scale))
				if source_normals.size() == source_vertices.size():
					var n := source_normals[v]
					normals.append((side * n.x + up * n.y + forward * n.z).normalized())
				else:
					normals.append(up)
				if source_uvs.size() == source_vertices.size():
					uvs.append(source_uvs[v])
			for index in source_indices:
				indices.append(first + index)
		surface.vertices = vertices
		surface.normals = normals
		surface.uvs = uvs
		surface.indices = indices


static func _frame_at(line: PackedVector3Array, lengths: PackedFloat32Array,
		tangents: PackedVector3Array, distance: float) -> Array:
	var low := 0
	var high := lengths.size() - 1
	while high - low > 1:
		var mid := (low + high) / 2
		if lengths[mid] <= distance:
			low = mid
		else:
			high = mid
	var span := maxf(lengths[high] - lengths[low], 1e-6)
	var t := clampf((distance - lengths[low]) / span, 0.0, 1.0)
	var point := line[low].lerp(line[high], t)
	var forward := tangents[low].lerp(tangents[high], t).normalized()
	var level := Vector3(forward.x, 0.0, forward.z)
	if level.length_squared() < 1e-8:
		level = Vector3(line[high].x - line[low].x, 0.0, line[high].z - line[low].z)
		if level.length_squared() < 1e-8:
			level = Vector3.FORWARD
	level = level.normalized()
	var side := Vector3(level.z, 0.0, -level.x)
	var up := forward.cross(side).normalized()
	return [point, side, up, forward]
