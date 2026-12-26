class_name DeepSnowMesh
## The deep snow's mesh: every hex split into small triangles, lying on the
## ground. The shader lifts them. COLOR.r says how far the layer has risen at
## a point (0 along its edges, 1 further in), UV which way and how fast, so it
## is rounded wherever it ends and one mass wherever it goes on.

## How far in from an edge it is at full height, in hex sizes.
const ROUNDING := 0.42
## How far it bulges over its edge, in hex sizes.
const BULGE := 0.07


## The mesh of `hexes`, in map space, or null if there are none. `goes_on`
## says whether the snow of one hex runs on into another
## (func(hex, other) -> bool). `cuts` is the number of parts along an edge.
static func build(grid: HexGrid, hexes: Array, goes_on: Callable, cuts: int) -> ArrayMesh:
	if hexes.is_empty():
		return null
	var points: Array[Vector2] = []
	var triangles := PackedInt32Array()
	_cut_hex(cuts, points, triangles)
	# The edges near a hex: its own and its neighbours', each as its two ends.
	var edges: Array[PackedVector2Array] = []
	var owners: Array[Vector2i] = []
	var directions := PackedInt32Array()
	for near in 7:
		var other := Vector2i.ZERO if near == 6 else HexGrid.DIRECTIONS[near]
		var middle := _centre(other)
		for k in 6:
			owners.append(other)
			directions.append(k)
			edges.append(PackedVector2Array([middle + _corner(k), middle + _corner(k + 1)]))

	# How far every point is from each of them, and which way.
	var gaps: Array[PackedFloat32Array] = []
	var aways: Array[PackedVector2Array] = []
	for end in edges:
		var gap_row := PackedFloat32Array()
		var away_row := PackedVector2Array()
		for point in points:
			var nearest := Geometry2D.get_closest_point_to_segment(point, end[0], end[1])
			var distance := point.distance_to(nearest)
			gap_row.append(distance)
			away_row.append((point - nearest) / distance if distance > 0.001 else -(end[0] + end[1]).normalized())
		gaps.append(gap_row)
		aways.append(away_row)

	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for hex: Vector2i in hexes:
		var ends := PackedInt32Array()
		var runs_on := PackedByteArray()
		for near in 7:
			runs_on.append(1 if near == 6 or goes_on.call(hex, hex + HexGrid.DIRECTIONS[near]) else 0)
		for i in edges.size():
			var from := hex + owners[i]
			if runs_on[i / 6] and not goes_on.call(from, from + HexGrid.DIRECTIONS[directions[i]]):
				ends.append(i)
		var first := vertices.size()
		var centre := grid.axial_to_world(hex)
		var y := grid.level_to_y(grid.get_height(hex))
		for i in points.size():
			var point := points[i]
			var gap := ROUNDING
			var inwards := Vector2.ZERO
			for end in ends:
				if gaps[end][i] < gap:
					gap = gaps[end][i]
					inwards = aways[end][i]
			if gap >= ROUNDING:
				vertices.append(Vector3(centre.x + point.x * grid.hex_size, y, centre.z + point.y * grid.hex_size))
				colors.append(Color.RED)
				uvs.append(Vector2.ZERO)
				continue
			# A quarter circle: steep at the edge, level at the top.
			var t := gap / ROUNDING
			var body := sqrt(1.0 - (1.0 - t) * (1.0 - t))
			var steep := minf((1.0 - t) / maxf(body, 0.25), 3.0) / ROUNDING
			var at := point - inwards * BULGE * (1.0 - t)
			vertices.append(Vector3(centre.x + at.x * grid.hex_size, y, centre.z + at.y * grid.hex_size))
			colors.append(Color(body, 0.0, 0.0))
			uvs.append(inwards * steep / grid.hex_size)
		for index in triangles:
			indices.append(first + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Splits a hex of size 1 into 6 x cuts x cuts triangles.
static func _cut_hex(cuts: int, points: Array[Vector2], triangles: PackedInt32Array) -> void:
	var numbers: Dictionary[Vector2i, int] = {}
	for k in 6:
		var a := _corner(k) / cuts
		var b := _corner(k + 1) / cuts
		var spot := func(i: int, j: int) -> int:
			var at := a * i + b * j
			# Neighbouring wedges share the points between them.
			var key := Vector2i((at * 1000.0).round())
			if not numbers.has(key):
				numbers[key] = points.size()
				points.append(at)
			return numbers[key]
		for i in cuts:
			for j in cuts - i:
				triangles.append_array([spot.call(i, j), spot.call(i + 1, j), spot.call(i, j + 1)])
				if i + j < cuts - 1:
					triangles.append_array([spot.call(i + 1, j), spot.call(i + 1, j + 1), spot.call(i, j + 1)])


static func _corner(k: int) -> Vector2:
	return Vector2.from_angle(k * PI / 3.0)


static func _centre(hex: Vector2i) -> Vector2:
	return Vector2(1.5 * hex.y, HexGrid.SQRT3 * (hex.x + hex.y * 0.5))
