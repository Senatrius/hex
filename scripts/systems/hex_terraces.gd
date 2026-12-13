class_name HexTerraces
extends RefCounted
## The terraced terrain style, after Catlike Coding's Hex Map: every hex has a
## flat core (style.core_size of the hex), and the band between two cores is a
## bridge that carries the difference:
## - equal levels: flat;
## - a slope (fewer levels than style.cliff_levels): terraces, with
##   style.terraces flat steps per level and ramps between them;
## - a cliff: one steep face.
## Where three hexes meet, a corner triangle joins their bridges; terraces fan
## around it. Hex edges are split into style.edge_segments pieces and every
## point is pushed sideways a little by noise (style.edge_wobble), so edges are
## not ruler-straight. Heights are never pushed, so cores stay flat.
##
## Each hex builds its core, the bridges towards DIRECTIONS 0 to 2 and the
## corners between 0-1 and 1-2, so everything is built once and chunks can be
## built separately. Usage: build_chunk(grid, hexes, style).

enum Edge { FLAT, SLOPE, CLIFF }


static func build_chunk(grid: HexGrid, hexes: Array, style: HexTerrain.Style) -> HexTerrain.MeshData:
	var builder := Builder.new(grid, style)
	for hex: Vector2i in hexes:
		builder.add_hex(hex)
	return builder.data


## The flat core of a hex, in map space X/Z, shrunk by the edge wobble so
## things placed inside stay on flat ground.
static func top_polygon(grid: HexGrid, hex: Vector2i, style: HexTerrain.Style) -> PackedVector2Array:
	var builder := Builder.new(grid, style)
	var centre := builder.centre_of(hex)
	var core := builder.core_corners(hex)

	var shrink := 1.0 - style.edge_wobble / maxf(grid.hex_size * style.core_size * 0.866, 0.001)
	for k in core.size():
		core[k] = centre + (core[k] - centre) * maxf(shrink, 0.1)
	return core


## A map-space X/Z point pushed sideways by the style's edge wobble, the same
## way everywhere, so anything wobbled with it lines up.
static func wobble(style: HexTerrain.Style, point: Vector2) -> Vector2:
	if style.edge_wobble <= 0.0 or style.wobble_noise == null:
		return point
	var noise := style.wobble_noise
	return point + Vector2(noise.get_noise_2d(point.x * 3.0, point.y * 3.0),
			noise.get_noise_2d(point.x * 3.0 + 517.0, point.y * 3.0 - 211.0)) * style.edge_wobble


class Builder:
	var grid: HexGrid
	var style: HexTerrain.Style
	var data := HexTerrain.MeshData.new()
	var _cores := {}

	func _init(p_grid: HexGrid, p_style: HexTerrain.Style) -> void:
		grid = p_grid
		style = p_style

	func add_hex(hex: Vector2i) -> void:
		var level := _level(hex)
		var centre := centre_of(hex)
		# The flat core, in rings around the centre so bumps have points to
		# move: a fan to the first ring, then strips out to the edge.
		var rings := maxi(style.surface_rings, 1)
		# Which core edges drop off a cliff, for the light rim along cliff tops
		# (the shader draws it from the marks on the outer ring's points).
		var drops: Array[bool] = []
		for k in 6:
			drops.append(_drops_off_cliff(hex, k))
		for k in 6:
			var edge := _edge_points(hex, k)
			var rim := PackedFloat32Array()
			for i in edge.size():
				var on_cliff := drops[k]
				# A corner is also on the next or previous edge.
				if i == 0:
					on_cliff = on_cliff or drops[(k + 5) % 6]
				elif i == edge.size() - 1:
					on_cliff = on_cliff or drops[(k + 1) % 6]
				rim.append(1.0 if on_cliff else 0.0)
			var inner := PackedVector2Array()
			for ring in range(1, rings + 1):
				var t := float(ring) / rings
				# The last ring is the edge itself, bit for bit, so it meets
				# the bridges and corners exactly.
				var outer := edge
				if ring < rings:
					outer = PackedVector2Array()
					for point in edge:
						outer.append(centre + (point - centre) * t)
				var marked := ring == rings
				for i in outer.size() - 1:
					var mark := rim[i] if marked else 0.0
					var next_mark := rim[i + 1] if marked else 0.0
					if ring == 1:
						_triangle([centre, level], [outer[i], level], [outer[i + 1], level], false,
								Vector3(0.0, mark, next_mark))
					else:
						_triangle([inner[i], level], [outer[i], level], [outer[i + 1], level], false,
								Vector3(0.0, mark, next_mark))
						_triangle([inner[i], level], [outer[i + 1], level], [inner[i + 1], level],
								false, Vector3(0.0, next_mark, 0.0))
				inner = outer
		for d in 3:
			var other := hex + HexGrid.DIRECTIONS[d]
			if grid.has_hex(other):
				_add_bridge(hex, d, other)
		for d in 2:
			var a := hex + HexGrid.DIRECTIONS[d]
			var b := hex + HexGrid.DIRECTIONS[d + 1]
			if grid.has_hex(a) and grid.has_hex(b):
				_add_corner(hex, d, a, b)

	func centre_of(hex: Vector2i) -> Vector2:
		var centre := grid.axial_to_world(hex)
		return Vector2(centre.x, centre.z)

	## The six corners of a hex's flat core (unwobbled by the edge noise).
	func core_corners(hex: Vector2i) -> PackedVector2Array:
		if _cores.has(hex):
			return _cores[hex]
		var centre := centre_of(hex)
		var corners := grid.corners_2d(hex)
		for k in 6:
			corners[k] = centre + (corners[k] - centre) * style.core_size
		_cores[hex] = corners
		return corners

	func _level(hex: Vector2i) -> int:
		return maxi(grid.get_height(hex), 0)

	## Points along edge k of a hex's core, from corner k to corner k + 1.
	func _edge_points(hex: Vector2i, k: int) -> PackedVector2Array:
		var core := core_corners(hex)
		var start := core[k]
		var end := core[(k + 1) % 6]
		var points := PackedVector2Array()
		var segments := maxi(style.edge_segments, 1)
		for i in segments + 1:
			points.append(start.lerp(end, float(i) / segments))
		return points

	func _edge_type(a: int, b: int) -> Edge:
		var difference := absi(a - b)
		if difference == 0:
			return Edge.FLAT
		return Edge.CLIFF if difference >= style.cliff_levels else Edge.SLOPE

	## The bridge between a hex's core edge d and its neighbour's.
	func _add_bridge(hex: Vector2i, d: int, other: Vector2i) -> void:
		var near := _edge_points(hex, d)
		var far := _edge_points(other, (d + 3) % 6)
		far.reverse()
		var a := _level(hex)
		var b := _level(other)
		# Give ordinary land/water transitions a shallow, softly tapered beach.
		# High differences remain cliffs and keep the existing cliff treatment.
		if style.beaches_enabled and ((a == 0 and b > 0) or (b == 0 and a > 0)) \
				and _edge_type(a, b) != Edge.CLIFF:
			_add_coastal_bridge(near, far, a, b)
			return
		if _edge_type(a, b) == Edge.CLIFF:
			for i in near.size() - 1:
				_quad([near[i], a], [near[i + 1], a], [far[i + 1], b], [far[i], b], true)
			return
		var cuts := _cuts(a, b)
		for c in cuts.size() - 1:
			var u0 := cuts[c]
			var u1 := cuts[c + 1]
			var e0 := lerpf(a, b, u0)
			var e1 := lerpf(a, b, u1)
			for i in near.size() - 1:
				_quad([near[i].lerp(far[i], u0), e0], [near[i + 1].lerp(far[i + 1], u0), e0],
						[near[i + 1].lerp(far[i + 1], u1), e1], [near[i].lerp(far[i], u1), e1])

	## Builds a beach profile across a land/water bridge. Its deformation fades
	## towards both ends of the edge, so it joins the existing three-hex corner
	## triangles without requiring extra corner geometry.
	func _add_coastal_bridge(near: PackedVector2Array, far: PackedVector2Array,
			a: int, b: int) -> void:
		var land_on_near := a > 0
		var land_points: PackedVector2Array = near if land_on_near else far
		var water_points: PackedVector2Array = far if land_on_near else near
		var land_level := a if land_on_near else b
		var land_y := _height(_terrace_height(float(land_level)))
		var water_y := _height(_terrace_height(0.0))
		var shelf_y := clampf(style.water_surface_height + style.beach_shelf_lift,
				water_y + 0.01, land_y - 0.01)
		var land_color := style.color_of(land_level)
		var cuts := _coast_cuts()

		for i in land_points.size() - 1:
			var along0 := float(i) / float(land_points.size() - 1)
			var along1 := float(i + 1) / float(land_points.size() - 1)
			for band in cuts.size() - 1:
				var t0 := cuts[band]
				var t1 := cuts[band + 1]
				var p00 := _coast_point(land_points[i], water_points[i], t0, along0,
						land_level, land_y, water_y, shelf_y)
				var p01 := _coast_point(land_points[i + 1], water_points[i + 1], t0, along1,
						land_level, land_y, water_y, shelf_y)
				var p11 := _coast_point(land_points[i + 1], water_points[i + 1], t1, along1,
						land_level, land_y, water_y, shelf_y)
				var p10 := _coast_point(land_points[i], water_points[i], t1, along0,
						land_level, land_y, water_y, shelf_y)

				var c00 := _coast_color(t0, along0, land_color)
				var c01 := _coast_color(t0, along1, land_color)
				var c11 := _coast_color(t1, along1, land_color)
				var c10 := _coast_color(t1, along0, land_color)
				data.triangle(p00, p01, p11, c00, c01, c11,
						HexTerrain.KIND_BEACH, Vector3.UP)
				data.triangle(p00, p11, p10, c00, c11, c10,
						HexTerrain.KIND_BEACH, Vector3.UP)

	## Cross-shore samples include the shelf boundaries plus evenly spaced
	## points for curved ramps. The additional geometry is limited to beaches.
	func _coast_cuts() -> PackedFloat32Array:
		var subdivisions := maxi(style.beach_subdivisions, 2)
		var values := [0.0, style.beach_start, style.beach_end, 1.0]
		for i in range(1, subdivisions):
			values.append(float(i) / float(subdivisions))
		values.sort()
		var cuts := PackedFloat32Array()
		for value: float in values:
			if cuts.is_empty() or value - cuts[-1] > 0.0001:
				cuts.append(value)
		return cuts

	## A point on the coastal bridge. At either edge endpoint `along` is 0 or 1,
	## so the profile returns to the original terrain interpolation and meets
	## the existing corner triangles exactly.
	func _coast_point(land_point: Vector2, water_point: Vector2, t: float, along: float,
			land_level: int, land_y: float, water_y: float, shelf_y: float) -> Vector3:
		var point := land_point.lerp(water_point, t)
		var placed := _wobble(point)
		var interpolated_level := lerpf(float(land_level), 0.0, t)
		var baseline_y := _height(_terrace_height(interpolated_level))
		var profile_y: float
		if t < style.beach_start:
			profile_y = lerpf(land_y, shelf_y,
					_smooth01(t / maxf(style.beach_start, 0.0001)))
		elif t <= style.beach_end:
			profile_y = shelf_y
		else:
			profile_y = lerpf(shelf_y, water_y,
					_smooth01((t - style.beach_end) / maxf(1.0 - style.beach_end, 0.0001)))
		var taper := sin(PI * along)
		var y := lerpf(baseline_y, profile_y, taper) + grid.surface_offset(placed)
		return Vector3(placed.x, y, placed.y)

	## Vertex tint fades from the land palette into sand and then the sea floor.
	## It also fades at the ends of the edge to match the unmodified corners.
	func _coast_color(t: float, along: float, land_color: Color) -> Color:
		var coast_color: Color
		if t < style.beach_start:
			coast_color = land_color.lerp(style.beach_color,
					_smooth01(t / maxf(style.beach_start, 0.0001)))
		elif t <= style.beach_end:
			coast_color = style.beach_color
		else:
			coast_color = style.beach_color.lerp(style.floor_color,
					_smooth01((t - style.beach_end) / maxf(1.0 - style.beach_end, 0.0001)))
		return land_color.lerp(coast_color, sin(PI * along))

	static func _smooth01(value: float) -> float:
		var t := clampf(value, 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)

	## Where (0..1 from level a to b) the terrace shape changes between flat and
	## ramp, ends included.
	func _cuts(a: float, b: float) -> PackedFloat32Array:
		var cuts := PackedFloat32Array([0.0])
		if a != b:
			var low := minf(a, b)
			var high := maxf(a, b)
			var steps := 2 * style.terraces + 1
			for level in range(floori(low), ceili(high) + 1):
				for k in steps + 1:
					var value := level + float(k) / steps
					if value > low + 1e-5 and value < high - 1e-5:
						cuts.append((value - a) / (b - a))
			cuts.sort()
		cuts.append(1.0)
		return cuts

	## The corner triangle where a hex and its neighbours in directions d and
	## d + 1 meet.
	func _add_corner(hex: Vector2i, d: int, a_hex: Vector2i, b_hex: Vector2i) -> void:
		var corner: Array = [core_corners(hex)[(d + 1) % 6], _level(hex)]
		var a: Array = [core_corners(a_hex)[(d + 3) % 6], _level(a_hex)]
		var b: Array = [core_corners(b_hex)[(d + 5) % 6], _level(b_hex)]
		# Lowest first, keeping the order around the triangle.
		if corner[1] <= a[1]:
			if corner[1] <= b[1]:
				_corner(corner, a, b)
			else:
				_corner(b, corner, a)
		elif a[1] <= b[1]:
			_corner(a, b, corner)
		else:
			_corner(b, corner, a)

	## bottom is the lowest of the three. Without cliffs, the triangle is cut
	## along the terrace lines, so terraces fan around it. With a cliff, the
	## terraces of the slopes meet one point on the cliff, as in Catlike Coding's
	## Hex Map part 3.
	func _corner(bottom: Array, left: Array, right: Array) -> void:
		var left_type := _edge_type(bottom[1], left[1])
		var right_type := _edge_type(bottom[1], right[1])
		var top_type := _edge_type(left[1], right[1])
		if left_type != Edge.CLIFF and right_type != Edge.CLIFF and top_type != Edge.CLIFF:
			_terraced_triangle([bottom, left, right])
		elif left_type == Edge.SLOPE and right_type == Edge.CLIFF:
			_slope_meets_cliff(bottom, left, right)
		elif left_type == Edge.CLIFF and right_type == Edge.SLOPE:
			_slope_meets_cliff(bottom, right, left)
		elif left_type == Edge.CLIFF and right_type == Edge.CLIFF and top_type == Edge.SLOPE:
			# The slope's higher end meets the cliff down to the bottom.
			if left[1] < right[1]:
				_slope_meets_cliff(right, left, bottom)
			else:
				_slope_meets_cliff(left, right, bottom)
		else:
			_triangle(bottom, left, right, true)

	## begin -> slope_end is a slope; begin -> cliff_end a cliff, with
	## slope_end's level between the other two. The slope's terraces all run to
	## one point on the cliff edge at slope_end's level; from there the rest of
	## the triangle closes up.
	func _slope_meets_cliff(begin: Array, slope_end: Array, cliff_end: Array) -> void:
		var t := float(slope_end[1] - begin[1]) / float(cliff_end[1] - begin[1])
		# On the cliff edge as built, after the wobble moved its ends, so it
		# lies exactly on the cliff bridge's side.
		var start: Vector2 = begin[0]
		var placed := _wobble(start).lerp(_wobble(cliff_end[0]), t)
		# Its bump is likewise in line with the ends' bumps, so the ground's
		# bumps don't open a crack along the cliff's side.
		var bump := lerpf(grid.surface_offset(_wobble(start)),
				grid.surface_offset(_wobble(cliff_end[0])), t)
		var boundary: Array = [start.lerp(cliff_end[0], t), lerpf(begin[1], cliff_end[1], t), placed,
				bump]
		_fan(begin, slope_end, boundary)
		if _edge_type(slope_end[1], cliff_end[1]) == Edge.SLOPE:
			_fan(slope_end, cliff_end, boundary)
		else:
			_triangle(slope_end, cliff_end, boundary, true)

	## Triangles from every terrace step along from -> to, to one point.
	func _fan(from: Array, to: Array, point: Array) -> void:
		var cuts := _cuts(from[1], to[1])
		var start: Vector2 = from[0]
		for c in cuts.size() - 1:
			var a := [start.lerp(to[0], cuts[c]), lerpf(from[1], to[1], cuts[c])]
			var b := [start.lerp(to[0], cuts[c + 1]), lerpf(from[1], to[1], cuts[c + 1])]
			_triangle(a, b, point)

	## A triangle whose level changes evenly across it, cut into slices along
	## the terrace lines so each slice is flat or one ramp.
	func _terraced_triangle(corners: Array) -> void:
		var low := minf(minf(corners[0][1], corners[1][1]), corners[2][1])
		var high := maxf(maxf(corners[0][1], corners[1][1]), corners[2][1])
		if high - low < 1e-5:
			_triangle(corners[0], corners[1], corners[2])
			return
		var cuts := _cuts(low, high)
		for c in cuts.size() - 1:
			var slice := _clip(corners, lerpf(low, high, cuts[c]), lerpf(low, high, cuts[c + 1]))
			for i in range(1, slice.size() - 1):
				_triangle(slice[0], slice[i], slice[i + 1])

	## The part of a polygon (of [point, level] corners, level changing
	## evenly) with level between low and high.
	static func _clip(polygon: Array, low: float, high: float) -> Array:
		var clipped := _clip_side(polygon, low, true)
		return _clip_side(clipped, high, false)

	static func _clip_side(polygon: Array, limit: float, keep_above: bool) -> Array:
		var result: Array = []
		for i in polygon.size():
			var a: Array = polygon[i]
			var b: Array = polygon[(i + 1) % polygon.size()]
			var a_in: bool = (a[1] >= limit - 1e-6) if keep_above else (a[1] <= limit + 1e-6)
			var b_in: bool = (b[1] >= limit - 1e-6) if keep_above else (b[1] <= limit + 1e-6)
			if a_in:
				result.append(a)
			if a_in != b_in:
				var t: float = (limit - a[1]) / (b[1] - a[1])
				var point: Vector2 = a[0]
				result.append([point.lerp(b[0], t), limit])
		return result

	## Whether core edge k of `hex` is the top of a cliff: the neighbour that
	## way is on the map and at least cliff_levels lower.
	func _drops_off_cliff(hex: Vector2i, k: int) -> bool:
		var other := hex + HexGrid.DIRECTIONS[k]
		return grid.has_hex(other) and _level(hex) - _level(other) >= style.cliff_levels

	func _quad(a: Array, b: Array, c: Array, d: Array, cliff: bool = false) -> void:
		_triangle(a, b, c, cliff)
		_triangle(a, c, d, cliff)

	## A triangle of [point, level] corners. Points are pushed by the edge
	## wobble, unless a third entry gives where the point goes instead;
	## heights follow the terrace shape of the level. Which side is the front
	## comes from the points before the wobble, where the terrain is one
	## surface over the ground; so a steep face the wobble tips over still
	## faces the same way as its neighbours.
	## `marks` (ground only) go to the shader with each corner: 1 on a cliff's
	## top edge. Cliff triangles mark how far up the face each corner is.
	func _triangle(a: Array, b: Array, c: Array, cliff: bool = false,
			marks: Vector3 = Vector3.ZERO) -> void:
		var flat_a: Vector2 = a[0]
		if (b[0] - flat_a).cross(c[0] - flat_a) < 0.0:
			var swap := b
			b = c
			c = swap
			marks = Vector3(marks.x, marks.z, marks.y)
		var pa := _place(a)
		var pb := _place(b)
		var pc := _place(c)
		var ca: Color
		var cb: Color
		var cc: Color
		var kind := HexTerrain.KIND_GROUND
		if cliff:
			ca = style.cliff_color
			cb = ca
			cc = ca
			kind = HexTerrain.KIND_CLIFF
			# 0 at the foot of the face, 1 at its top.
			var low := minf(minf(a[1], b[1]), c[1])
			var high := maxf(maxf(a[1], b[1]), c[1])
			var span := maxf(high - low, 1e-5)
			marks = Vector3((a[1] - low) / span, (b[1] - low) / span, (c[1] - low) / span)
		else:
			ca = _color_at(a[1])
			cb = _color_at(b[1])
			cc = _color_at(c[1])
		data.add_triangle(pa, pb, pc, ca, cb, cc, kind, marks)

	## Where a [point, level] (or a boundary point: [point, level, placed point,
	## bump]) ends up: wobbled sideways, at its terrace height plus the ground's
	## bump there (see HexGrid.surface_offset()).
	func _place(corner: Array) -> Vector3:
		var point: Vector2 = corner[2] if corner.size() > 2 else _wobble(corner[0])
		var level: float = corner[1]
		var bump: float = corner[3] if corner.size() > 3 else grid.surface_offset(point)
		return Vector3(point.x, _height(_terrace_height(level)) + bump, point.y)

	func _wobble(point: Vector2) -> Vector2:
		return HexTerraces.wobble(style, point)

	## Terraces: within every level, ramps and flat steps take turns, starting
	## and ending with a ramp; style.terraces flat steps per level.
	func _terrace_height(level: float) -> float:
		var whole := floorf(level)
		var steps := 2 * style.terraces + 1
		var position := (level - whole) * steps
		var part := mini(floori(position), steps - 1)
		var rise := 1.0 / (style.terraces + 1)
		@warning_ignore("integer_division")
		var ramps_before := (part + 1) / 2
		if part % 2 == 0:
			return whole + (ramps_before + (position - part)) * rise
		return whole + ramps_before * rise

	## World height of a (terraced) level. Level 0 is the sea floor, so the
	## shore's terraces stretch down to it.
	func _height(level: float) -> float:
		if level < 1.0:
			return lerpf(-style.base_depth, style.level_height, level)
		return level * style.level_height

	func _color_at(level: float) -> Color:
		var below := floori(level)
		var above := ceili(level)
		var low_color := _level_color(below)
		if above == below:
			return low_color
		return low_color.lerp(_level_color(above), level - below)

	func _level_color(level: int) -> Color:
		return style.color_of(level)
