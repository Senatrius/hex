extends RefCounted
class_name PolygonFill

const WORK_TRANSFORMS: Array[Vector2] = [
	Vector2(10.0, 0.0137),
	Vector2(7.3, 0.31),
	Vector2(13.1, 1.07),
]

const BRIDGE_WIDTH: float = 0.01

## Returns the triangles as indices, three per triangle, into all loop points
## numbered in order: the first loop's points, then the second loop's, and so on.
## Callers should not rely on the winding of the triangles.
static func triangulate(loops: Array[PackedVector2Array]) -> PackedInt32Array:
	var first_ids := PackedInt32Array()
	var next_id := 0
	var outers: Array[PackedVector2Array] = []
	var outer_loops := PackedInt32Array()
	var holes: Array[PackedVector2Array] = []
	var hole_loops := PackedInt32Array()
	for i in loops.size():
		first_ids.append(next_id)
		next_id += loops[i].size()
		if Geometry2D.is_polygon_clockwise(loops[i]):
			holes.append(loops[i])
			hole_loops.append(i)
		else:
			outers.append(loops[i])
			outer_loops.append(i)

	var holes_per_outer := _assign_holes(outers, holes)

	var triangles := PackedInt32Array()
	for i in outers.size():
		var outer_holes := PackedInt32Array()
		for hole_index in holes_per_outer[i]:
			outer_holes.append(hole_loops[hole_index])

		var filled := PackedInt32Array()
		for work_transform in WORK_TRANSFORMS:
			filled = _fill(loops, first_ids, outer_loops[i], outer_holes,
					work_transform.x, work_transform.y)
			if not filled.is_empty():
				break
		if filled.is_empty():
			push_warning("PolygonFill: could not triangulate an outline with %d points" % outers[i].size())
		triangles.append_array(filled)
	return triangles


## Triangulates one outline and its holes (all given as indices into `loops`),
## working in a moved, scaled and turned copy. Returns an empty array if Godot's
## triangulator gives up.
static func _fill(loops: Array[PackedVector2Array], first_ids: PackedInt32Array,
		outer_loop: int, hole_loops: PackedInt32Array, scale: float,
		rotation: float) -> PackedInt32Array:
	var outer := loops[outer_loop]
	var center := _bounds(outer).get_center()
	var polygon := _to_work(outer, center, scale, rotation)
	var ids := _id_range(first_ids[outer_loop], outer.size())

	var work_holes: Array[PackedVector2Array] = []
	var hole_ids: Array[PackedInt32Array] = []
	for hole_loop in hole_loops:
		work_holes.append(_to_work(loops[hole_loop], center, scale, rotation))
		hole_ids.append(_id_range(first_ids[hole_loop], loops[hole_loop].size()))

	# Rightmost holes first, so each bridge only has to cross already merged parts.
	var order := range(work_holes.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return work_holes[a][_rightmost_index(work_holes[a])].x \
				> work_holes[b][_rightmost_index(work_holes[b])].x)
	for h: int in order:
		if not _bridge_hole(polygon, ids, work_holes[h], hole_ids[h]):
			push_warning("PolygonFill: could not connect a hole, skipping it")

	var triangles := PackedInt32Array()
	for index in Geometry2D.triangulate_polygon(polygon):
		triangles.append(ids[index])
	return triangles


static func _id_range(first: int, count: int) -> PackedInt32Array:
	var ids := PackedInt32Array()
	ids.resize(count)
	for i in count:
		ids[i] = first + i
	return ids


static func _to_work(points: PackedVector2Array, center: Vector2, scale: float,rotation: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(points.size())

	for i in points.size():
		result[i] = ((points[i] - center) * scale).rotated(rotation)
	return result

static func _assign_holes(outers: Array[PackedVector2Array], holes: Array[PackedVector2Array]) -> Array[PackedInt32Array]:
	var bounds: Array[Rect2] = []
	var areas := PackedFloat32Array()
	var holes_per_outer: Array[PackedInt32Array] = []

	for outer in outers:
		bounds.append(_bounds(outer))
		areas.append(absf(_signed_area(outer)))
		holes_per_outer.append(PackedInt32Array())

	for h in holes.size():
		var hole := holes[h]
		var best := -1

		for sample in 3:
			var point := hole[hole.size() * sample / 3]
			for i in outers.size():
				if best != -1 and areas[i] >= areas[best]:
					continue
				if bounds[i].has_point(point) and Geometry2D.is_point_in_polygon(point, outers[i]):
					best = i

			if best != -1:
				break

		if best == -1:
			push_warning("PolygonFill: found a hole outside every outline, skipping it")
			continue

		holes_per_outer[best].append(h)

	return holes_per_outer

static func _bridge_hole(polygon: PackedVector2Array, ids: PackedInt32Array, hole: PackedVector2Array, hole_ids: PackedInt32Array) -> bool:
	var hole_index := _rightmost_index(hole)
	var bridge_index := _find_bridge_vertex(polygon, hole[hole_index])
	var bridge_start := polygon[bridge_index]
	var hole_start := hole[hole_index]

	if bridge_index == -1:
		return false

	var direction := (hole_start - bridge_start).normalized()
	var side := Vector2(direction.y, -direction.x) * BRIDGE_WIDTH
	var merged := polygon.slice(0, bridge_index + 1)
	var merged_ids := ids.slice(0, bridge_index + 1)

	merged.append_array(hole.slice(hole_index))
	merged_ids.append_array(hole_ids.slice(hole_index))
	merged.append_array(hole.slice(0, hole_index))
	merged_ids.append_array(hole_ids.slice(0, hole_index))
	merged.append(hole_start + side)
	merged_ids.append(hole_ids[hole_index])
	merged.append(bridge_start + side)
	merged_ids.append(ids[bridge_index])
	merged.append_array(polygon.slice(bridge_index + 1))
	merged_ids.append_array(ids.slice(bridge_index + 1))

	polygon.resize(merged.size())
	ids.resize(merged_ids.size())

	for i in merged.size():
		polygon[i] = merged[i]
		ids[i] = merged_ids[i]

	return true

static func _find_bridge_vertex(polygon: PackedVector2Array, point: Vector2) -> int:
	var count := polygon.size()
	var hit_x := INF
	var candidate := -1

	for i in count:
		var a := polygon[i]
		var b := polygon[(i + 1) % count]

		if (a.y > point.y) == (b.y > point.y):
			continue

		var x := a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x)
		if x < point.x or x >= hit_x:
			continue

		hit_x = x
		candidate = i if a.x > b.x else (i + 1) % count

	if candidate == -1:
		return -1

	var hit := Vector2(hit_x, point.y)
	var guess := polygon[candidate]
	var best := candidate
	var best_angle := absf((guess - point).angle())
	var best_distance := point.distance_squared_to(guess)

	for i in count:
		var vertex := polygon[i]

		if i == candidate or vertex.x <= point.x:
			continue

		if not _is_in_triangle(vertex, point, hit, guess):
			continue

		var angle := absf((vertex - point).angle())
		var distance := point.distance_squared_to(vertex)

		if angle < best_angle - 1e-6 or (angle < best_angle + 1e-6 and distance < best_distance):
			best_angle = angle
			best_distance = distance
			best = i

	return best

static func _is_in_triangle(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var winding := signf((b - a).cross(c - a))
	if winding == 0.0:
		return false

	var tolerance := -0.00001

	return (b - a).cross(point - a) * winding >= tolerance and (c - b).cross(point - b) * winding >= tolerance and (a - c).cross(point - c) * winding >= tolerance

static func _rightmost_index(points: PackedVector2Array) -> int:
	var best := 0

	for i in points.size():
		if points[i].x > points[best].x:
			best = i

	return best

static func _bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)

	for point in points:
		rect = rect.expand(point)

	return rect

static func _signed_area(points: PackedVector2Array) -> float:
	var area := 0.0
	var count := points.size()
	for i in count:
		area += points[i].cross(points[(i + 1) % count])
	return area * 0.5
