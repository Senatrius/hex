extends RefCounted
class_name TerrainGenerator

const TAUBIN_SHRINK: float = 0.5
const TAUBIN_INFLATE: float = -0.53

class MeshData:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func to_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()

		if indices.is_empty():
			return mesh

		var arrays := []

		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		return mesh

static func extract_all_outlines(grid: HexGrid, level_count: int) -> Array:
	var edges: Array[Dictionary] = []
	for level in level_count + 1:
		var level_edges: Dictionary[Vector2i, Vector2i] = {}
		edges.append(level_edges)

	for hex: Vector2i in grid.heights:
		var height := mini(grid.heights[hex], level_count)
		if height < 1:
			continue
		for direction in 6:
			var neighbour_height := grid.get_height(grid.neighbour(hex, direction))
			if neighbour_height >= height:
				continue
			var start := grid.corner_key(hex, direction)
			var end := grid.corner_key(hex, (direction + 1) % 6)
			for level in range(maxi(neighbour_height + 1, 1), height + 1):
				edges[level][start] = end

	var outlines: Array = []
	outlines.resize(level_count + 1)
	for level in range(1, level_count + 1):
		outlines[level] = _chain_loops(grid, edges[level])
	return outlines

static func _chain_loops(grid: HexGrid, next_corner: Dictionary) -> Array[PackedVector2Array]:
	var loops: Array[PackedVector2Array] = []
	for first: Vector2i in next_corner.keys():
		if not next_corner.has(first):
			continue  # Already used by an earlier loop.
		var loop := PackedVector2Array()
		var corner := first
		while next_corner.has(corner):
			loop.append(grid.corner_to_world(corner))
			var next: Vector2i = next_corner[corner]
			next_corner.erase(corner)
			corner = next
		loops.append(loop)
	return loops

## How the terrain mesh looks. Bundled so a chunk can be built with one call.
class Style:
	## Radius of the rounded edge along the top and bottom of every level.
	var bevel_size := 0.0
	var bevel_segments := 1
	var top_color := Color.WHITE
	var wall_color := Color.GRAY
	## 0..1: darkens walls towards their foot, a cheap stand-in for ambient
	## occlusion where a layer meets the one below.
	var wall_shade := 0.0
	## Thickness of one slab: outlines[n] gets its top at n * layer_height.
	## HexGrid.height_step for hex outlines, less for height field slices.
	var layer_height := 1.0
	## How far below y = 0 the lowest slab reaches.
	var base_depth := 1.0


## Cuts the outlines (from smooth_outlines(), extract_all_outlines() or
## TerrainField.outlines()) into square chunks of `chunk_size` world units. Then
## build each chunk listed by OutlineChunks.chunks() with build_chunk(), in any
## order.
static func split_into_chunks(outlines: Array, chunk_size: float,
		style: Style) -> OutlineChunks:
	var level_count := outlines.size() - 1
	var bounds := _outline_bounds(outlines)
	# Shift the chunk grid by an odd amount so chunk borders never line up with
	# hex corners exactly; an outline point right on a border is a special case
	# not worth handling.
	var origin := bounds.position - Vector2.ONE + Vector2(0.0137, 0.0291)
	var count := Vector2i(ceili((bounds.size.x + 2.0) / chunk_size),
			ceili((bounds.size.y + 2.0) / chunk_size))
	var chunks := OutlineChunks.new(origin, chunk_size, count, level_count)

	var bevel := _bevel_for(style)
	for level in range(1, level_count + 1):
		for loop: PackedVector2Array in outlines[level]:
			# Normals and bevel widths come from the whole loop, before cutting,
			# so they match on both sides of a chunk border.
			var squeeze := _bevel_widths(loop, bevel)
			if bevel > 0.0:
				for i in squeeze.size():
					squeeze[i] /= bevel
			chunks.add_loop(level, loop, _outline_normals(loop), squeeze)
	return chunks


## Builds the mesh of one chunk. Every outline level is a slab, style.layer_height
## thick: a flat top filling the outline, a rounded bevel curving outwards and
## down from its edge, a wall, and a bevel curving back in at the bottom. Where
## a cliff spans several levels, the bevels of neighbouring slabs meet on the
## shared outline, which shows every level as its own layer. Tops are also
## filled underneath higher slabs; that hidden part costs little and guarantees
## there are no gaps. Returns an empty mesh for a chunk with nothing in it
## (open sea).
static func build_chunk(chunks: OutlineChunks, chunk: Vector2i, style: Style) -> ArrayMesh:
	return build_chunk_data(chunks, chunk, style).to_mesh()


## build_chunk() without making the mesh. It only reads `chunks`, so worker
## threads can build several chunks at once; call to_mesh() on the result.
static func build_chunk_data(chunks: OutlineChunks, chunk: Vector2i, style: Style) -> MeshData:
	var data := MeshData.new()
	var bevel := _bevel_for(style)
	for level in range(1, chunks.level_count + 1):
		var pieces := chunks.pieces(chunk, level)
		var top_loops := chunks.top_loops(chunk, level)
		if pieces.is_empty() and top_loops.is_empty():
			continue

		var top := level * style.layer_height
		# The lowest slab reaches below water level so the water plane cuts it,
		# and it gets no bottom bevel since that is never seen.
		var has_bottom_bevel := level > 1
		var bottom := top - style.layer_height if has_bottom_bevel else -style.base_depth
		var profile := _slab_profile(top, bottom, bevel, style.bevel_segments,
				has_bottom_bevel, style.top_color, style.wall_color,
				style.wall_color.darkened(style.wall_shade))

		for piece: OutlineChunks.Piece in pieces:
			_add_slab_side(data, piece.points, piece.normals, piece.widths, profile, piece.closed)
		if not top_loops.is_empty():
			_add_top_face(data, top_loops, top, style.top_color)
	return data


static func _bevel_for(style: Style) -> float:
	return minf(style.bevel_size, style.layer_height * 0.5)


static func _outline_bounds(outlines: Array) -> Rect2:
	var bounds := Rect2()
	var first := true
	for level in range(1, outlines.size()):
		for loop: PackedVector2Array in outlines[level]:
			for point in loop:
				if first:
					bounds = Rect2(point, Vector2.ZERO)
					first = false
				else:
					bounds = bounds.expand(point)
	return bounds


static func _slab_profile(top: float, bottom: float, bevel: float, segments: int,
		has_bottom_bevel: bool, top_color: Color, wall_color: Color,
		wall_foot_color: Color) -> Array:
	var strips: Array = []
	var wall_bottom := bottom
	var wall_top := top - bevel

	if has_bottom_bevel and bevel > 0.0:
		wall_bottom = bottom + bevel
		strips.append(_bevel_arc(0.0, wall_bottom, bevel, -PI * 0.5, 0.0, segments, wall_foot_color))

	strips.append([[bevel, wall_bottom, 0.0, wall_foot_color], [bevel, wall_top, 0.0, wall_color]])

	if bevel > 0.0:
		strips.append(_bevel_arc(0.0, wall_top, bevel, 0.0, PI * 0.5, segments, top_color))

	return strips

static func _bevel_arc(center_offset: float, center_y: float, radius: float, from: float, to: float, segments: int, color: Color) -> Array:
	var rings: Array = []
	var steps := maxi(segments, 1)

	for i in steps + 1:
		var angle := lerpf(from, to, float(i) / steps)

		rings.append([center_offset + cos(angle) * radius, center_y + sin(angle) * radius,
				angle, color])

	return rings

## Adds one ring of vertices per profile ring, then joins neighbouring rings of
## the same strip with quads. `squeeze` scales the profile's sideways offsets per
## point (see _bevel_widths()). Open pieces (cut at a chunk border) do not join
## their last point back to the first.
static func _add_slab_side(data: MeshData, loop: PackedVector2Array,
		normals: PackedVector2Array, squeeze: PackedFloat32Array, profile: Array,
		closed: bool = true) -> void:
	var count := loop.size()
	var segments := count if closed else count - 1
	var vertices := data.vertices
	var vertex_normals := data.normals
	var colors := data.colors
	var indices := data.indices

	for strip: Array in profile:
		var first_ring := vertices.size()
		for ring: Array in strip:
			var offset: float = ring[0]
			var y: float = ring[1]
			var up := sin(float(ring[2]))
			var out := cos(float(ring[2]))
			var color: Color = ring[3]
			for i in count:
				var normal := normals[i]
				var point := loop[i] + normal * (offset * squeeze[i])
				vertices.append(Vector3(point.x, y, point.y))
				vertex_normals.append(Vector3(normal.x * out, up, normal.y * out))
				colors.append(color)

		for r in strip.size() - 1:
			var low := first_ring + r * count
			var high := low + count
			for i in segments:
				var j := (i + 1) % count
				indices.append(high + i)
				indices.append(low + j)
				indices.append(high + j)
				indices.append(high + i)
				indices.append(low + i)
				indices.append(low + j)

static func _add_top_face(data: MeshData, loops: Array[PackedVector2Array], y: float, color: Color) -> void:
	var first := data.vertices.size()
	var points := PackedVector2Array()
	for loop in loops:
		points.append_array(loop)
	for point in points:
		data.vertices.append(Vector3(point.x, y, point.y))
		data.normals.append(Vector3.UP)
		data.colors.append(color)

	var triangles := PolygonFill.triangulate(loops)
	for t in range(0, triangles.size(), 3):
		var a := triangles[t]
		var b := triangles[t + 1]
		var c := triangles[t + 2]
		if (points[b] - points[a]).cross(points[c] - points[a]) < 0.0:
			var swap := b
			b = c
			c = swap
		data.indices.append(first + a)
		data.indices.append(first + b)
		data.indices.append(first + c)

static func _outline_normals(loop: PackedVector2Array) -> PackedVector2Array:
	var count := loop.size()
	var normals := PackedVector2Array()

	normals.resize(count)

	for i in count:
		var tangent := (loop[(i + 1) % count] - loop[(i - 1 + count) % count]).normalized()
		normals[i] = Vector2(tangent.y, -tangent.x)

	return normals

static func _bevel_widths(loop: PackedVector2Array, bevel: float) -> PackedFloat32Array:
	var count := loop.size()
	var limits := PackedFloat32Array()

	limits.resize(count)

	for i in count:
		var to_point := loop[i] - loop[(i - 1 + count) % count]
		var from_point := loop[(i + 1) % count] - loop[i]
		var turn := to_point.angle_to(from_point)

		limits[i] = bevel

		if turn < 0.0:
			var radius := (to_point.length() + from_point.length()) * 0.5 / -turn
			limits[i] = minf(bevel, radius * 0.5)

	var widths := PackedFloat32Array()
	widths.resize(count)

	for i in count:
		widths[i] = minf(limits[i], minf(limits[(i - 1 + count) % count], limits[(i + 1) % count]))

	return widths

static func smooth_outlines(outlines: Array, iterations: int, max_offset: float,
		subdivisions: int) -> Array:
	var smoothed: Array = []
	smoothed.resize(outlines.size())
	var below: Dictionary[Vector2, Vector2] = {}

	for level in range(1, outlines.size()):
		var current: Dictionary[Vector2, Vector2] = {}
		var loops: Array[PackedVector2Array] = []

		for loop: PackedVector2Array in outlines[level]:
			var points := _smooth_loop(loop, iterations, max_offset, below)

			for i in loop.size():
				current[loop[i]] = points[i]
			for i in subdivisions:
				points = _chaikin_step(points)
			loops.append(points)

		smoothed[level] = loops
		below = current

	return smoothed


## Drops points that lie within `tolerance` of a straight line through their
## neighbours (see _simplify()). Returns the same layout as `outlines`.
static func simplify_outlines(outlines: Array, tolerance: float) -> Array:
	var simplified: Array = []
	simplified.resize(outlines.size())
	for level in range(1, outlines.size()):
		var loops: Array[PackedVector2Array] = []
		for loop: PackedVector2Array in outlines[level]:
			loops.append(_simplify(loop, tolerance))
		simplified[level] = loops
	return simplified


## simplify_outlines() for one loop.
static func simplify_loop(loop: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	return _simplify(loop, tolerance)


## Where in the noise each level reads its own variation (see roughen_outlines()).
## Far enough apart that neighbouring levels get unrelated values.
const LAYER_NOISE_SPACING: float = 37.0


## Roughens outlines into a jagged, cut-paper edge: every point is pushed in or
## out along its normal by `noise` read at its world position, by up to
## `amplitude`. Run it on subdivided outlines; the point spacing is the
## finest detail the noise can draw.
##
## Points at the same place on different levels read the same noise, so the
## layers of a cliff stay stacked. `layer_variation` (0..1) blends in noise
## that differs per level, so those layers stop lining up exactly, like stacked
## sheets of paper. Pushes are limited at tight curves so outlines never fold.
static func roughen_outlines(outlines: Array, noise: Noise, amplitude: float,
		layer_variation: float) -> Array:
	var roughened: Array = []
	roughened.resize(outlines.size())
	for level in range(1, outlines.size()):
		var layer := level * LAYER_NOISE_SPACING
		var loops: Array[PackedVector2Array] = []
		for loop: PackedVector2Array in outlines[level]:
			var normals := _outline_normals(loop)
			var limits := _push_limits(loop)
			var points := PackedVector2Array()
			points.resize(loop.size())
			for i in loop.size():
				var point := loop[i]
				var shared := noise.get_noise_2d(point.x, point.y)
				var own := noise.get_noise_3d(point.x, point.y, layer)
				var push := clampf(amplitude * lerpf(shared, own, layer_variation),
						-limits[i].y, limits[i].x)
				points[i] = point + normals[i] * push
			loops.append(points)
		roughened[level] = loops
	return roughened


## How far each point may be pushed outwards (x) and inwards (y) before the
## outline folds over itself: half the curve radius on the side the curve bends
## towards, unlimited on the other side. Each point also takes the smaller limit
## of its neighbours, so a limited spot fades in over a few points.
static func _push_limits(loop: PackedVector2Array) -> PackedVector2Array:
	var count := loop.size()
	var limits := PackedVector2Array()
	limits.resize(count)
	for i in count:
		var to_point := loop[i] - loop[(i - 1 + count) % count]
		var from_point := loop[(i + 1) % count] - loop[i]
		var turn := to_point.angle_to(from_point)
		var half_radius := INF
		if absf(turn) > 0.0001:
			half_radius = (to_point.length() + from_point.length()) * 0.25 / absf(turn)
		# Positive turns bend towards the land (a tip): pushing in is what folds.
		# Negative turns bend away from it (a notch): pushing out is what folds.
		limits[i] = Vector2(INF, half_radius) if turn > 0.0 else Vector2(half_radius, INF)

	var result := PackedVector2Array()
	result.resize(count)
	for i in count:
		var previous := limits[(i - 1 + count) % count]
		var next := limits[(i + 1) % count]
		result[i] = Vector2(minf(limits[i].x, minf(previous.x, next.x)),
				minf(limits[i].y, minf(previous.y, next.y)))
	return result


static func _smooth_loop(loop: PackedVector2Array, iterations: int, max_offset: float, pinned: Dictionary[Vector2, Vector2]) -> PackedVector2Array:
	var pinned_indices := PackedInt32Array()
	for i in loop.size():
		if pinned.has(loop[i]):
			pinned_indices.append(i)

	var points := loop.duplicate()
	_apply_pins(points, loop, pinned_indices, pinned)

	for i in iterations:
		points = _laplacian_step(points, TAUBIN_SHRINK)
		_apply_pins(points, loop, pinned_indices, pinned)

		points = _laplacian_step(points, TAUBIN_INFLATE)
		_apply_pins(points, loop, pinned_indices, pinned)

	for i in points.size():
		points[i] = loop[i] + (points[i] - loop[i]).limit_length(max_offset)

	_apply_pins(points, loop, pinned_indices, pinned)

	return points

static func _apply_pins(points: PackedVector2Array, loop: PackedVector2Array, pinned_indices: PackedInt32Array, pinned: Dictionary[Vector2, Vector2]) -> void:
	for i in pinned_indices:
		points[i] = pinned[loop[i]]

static func _laplacian_step(points: PackedVector2Array, factor: float) -> PackedVector2Array:
	var count := points.size()
	var result := PackedVector2Array()

	result.resize(count)

	for i in count:
		var previous := points[(i - 1 + count) % count]
		var next := points[(i + 1) % count]
		result[i] = points[i] + factor * ((previous + next) * 0.5 - points[i])

	return result

static func _chaikin_step(points: PackedVector2Array) -> PackedVector2Array:
	var count := points.size()
	var result := PackedVector2Array()

	result.resize(count * 2)

	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		result[i * 2] = a.lerp(b, 0.25)
		result[i * 2 + 1] = a.lerp(b, 0.75)

	return result

static func _simplify(points: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	var count := points.size()
	if tolerance <= 0.0 or count < 8:
		return points

	var furthest := 0
	for i in count:
		if points[i].distance_squared_to(points[0]) > points[furthest].distance_squared_to(points[0]):
			furthest = i
	var keep := PackedByteArray()
	keep.resize(count)
	keep[0] = 1
	keep[furthest] = 1

	var ranges := PackedInt32Array([0, furthest, furthest, count])
	while not ranges.is_empty():
		var end := ranges[ranges.size() - 1]
		var start := ranges[ranges.size() - 2]
		ranges.resize(ranges.size() - 2)
		var a := points[start]
		var b := points[end % count]
		var worst := -1
		var worst_distance := tolerance
		for i in range(start + 1, end):
			var distance := Geometry2D.get_closest_point_to_segment(points[i], a, b).distance_to(points[i])
			if distance > worst_distance:
				worst_distance = distance
				worst = i
		if worst != -1:
			keep[worst] = 1
			ranges.append_array(PackedInt32Array([start, worst, worst, end]))

	var result := PackedVector2Array()
	for i in count:
		if keep[i] == 1:
			result.append(points[i])
	return result
