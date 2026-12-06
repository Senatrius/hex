class_name RoadMesh
extends RefCounted
## A placeholder look for the road until path pieces get real art: a ribbon on
## top of the terrain, running from cell centre to cell centre. Between two
## cells on different levels it follows the terrain: flat across each hex's
## core, then a ramp over the slope between them (see centre_line()). Ramps up
## or down a cliff are ladders, drawn in their own colour with rungs. Bridge
## decks (see RoadNetwork) are flat at their own height and drawn in the
## ladder's wood colour.
## Cell centres are used because they always lie inside their visible cell, and
## the line between two neighbours' centres never crosses a third cell.


## Pieces each flat part of a segment is cut into, so the ribbon follows the
## ground's bumps (see HexGrid.surface_offset()).
const FLAT_STEPS := 3
## Pieces the ramp between two levels is cut into. On a ladder every other
## piece is a rung.
const RAMP_STEPS := 8


## Height of a deck over the player's own road above that road, as a part of
## hex_size (decks over drops and water clear what's under them anyway).
const OVERPASS_CLEARANCE := 0.3


## A spot on the ground of `hex`.
static func ground(grid: HexGrid, hex: Vector2i) -> RoadSpot:
	var spot := RoadSpot.new()
	spot.hex = hex
	spot.level = maxi(grid.get_height(hex), 0)
	return spot


## One point of a road's centre line: where it is, and how far it has gone
## from the first spot's height to the second's (0 to 1).
class LinePoint:
	var point: Vector2
	var blend: float
	## Part of a ladder's ramp.
	var climbing: bool
	## Part of a bridge deck.
	var deck := false

	func _init(p_point: Vector2, p_blend: float, p_climbing: bool) -> void:
		point = p_point
		blend = p_blend
		climbing = p_climbing


## The road's centre line from spot `from` to its neighbour `to`, in map-space
## X/Z, from one centre to the other: flat on `from`'s core, a ramp across the
## slope (or cliff) between the cores, flat on `to`'s core. Where the cores
## touch (the flat style), the ramp is a straight step up or down. A ladder
## (a cliff between two ground spots) is marked as climbing.
static func centre_line(grid: HexGrid, from: RoadSpot, to: RoadSpot) -> Array[LinePoint]:
	var a := _flat(grid, from.hex)
	var b := _flat(grid, to.hex)
	var climbing := not from.deck and not to.deck and absi(from.level - to.level) >= grid.cliff_levels
	# Where along the segment each core ends: core_size of the way to the edge,
	# which is halfway between the centres.
	var core_end := clampf(grid.core_size, 0.0, 1.0) * 0.5
	var points: Array[LinePoint] = []
	for i in FLAT_STEPS + 1:
		points.append(LinePoint.new(a.lerp(b, core_end * i / FLAT_STEPS), 0.0, false))
	if 1.0 - 2.0 * core_end < 0.001:
		# No slope between the cores: step straight to the other level.
		points.append(LinePoint.new(points[-1].point, 1.0, false))
		if climbing:
			points[-2].climbing = true
			points[-1].climbing = true
	else:
		points[-1].climbing = climbing
		for i in range(1, RAMP_STEPS + 1):
			var t := float(i) / RAMP_STEPS
			points.append(LinePoint.new(a.lerp(b, lerpf(core_end, 1.0 - core_end, t)), t,
					climbing))
	for i in range(1, FLAT_STEPS + 1):
		var s := lerpf(1.0 - core_end, 1.0, float(i) / FLAT_STEPS)
		points.append(LinePoint.new(a.lerp(b, s), 1.0, false))
	for point in points:
		point.deck = (from.deck and point.blend < 1.0) or (to.deck and point.blend > 0.0)
	return points


## Height of the road's centre line (without lift) at a point of it.
static func height_at(grid: HexGrid, from: RoadSpot, to: RoadSpot, point: Vector2, blend: float) -> float:
	return lerpf(from.height(grid, point), to.height(grid, point), blend)


## Builds a ribbon for road segments, each an Array [from, to] of RoadSpots, in
## map space. `width` and `lift` (height above the road) are in world units.
## `stubs`, each an Array [spot, direction] or [spot, direction, true], are
## short ends pointing out of a cell: to the edge of its flat core for open
## exits, or (with true) all the way to the cell's border, for exits that
## connect a site. Vertex colours carry `color`, and `ladder_color` on
## ladders (rungs a little darker); the material's albedo multiplies them.
static func build(grid: HexGrid, segments: Array, width: float, lift: float,
		color: Color = Color.WHITE, ladder_color: Color = Color.WHITE,
		stubs: Array = []) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var joints: Dictionary[RoadSpot, bool] = {}
	var half := width * 0.5
	var rung_color := ladder_color.darkened(0.35)

	for segment: Array in segments:
		var from: RoadSpot = segment[0]
		var to: RoadSpot = segment[1]
		var a := _flat(grid, from.hex)
		var b := _flat(grid, to.hex)
		var side := Vector2(b.y - a.y, a.x - b.x).normalized() * half
		var line := centre_line(grid, from, to)
		var rung := 0
		for i in line.size() - 1:
			var p0 := line[i]
			var p1 := line[i + 1]
			var piece_color := color
			if p0.climbing and p1.climbing:
				piece_color = rung_color if rung % 2 == 1 else ladder_color
				rung += 1
			elif p0.deck and p1.deck:
				piece_color = ladder_color
			_add_quad(vertices, colors, indices, piece_color,
					_on_line(grid, from, to, p0.point - side, p0, lift),
					_on_line(grid, from, to, p0.point + side, p0, lift),
					_on_line(grid, from, to, p1.point + side, p1, lift),
					_on_line(grid, from, to, p1.point - side, p1, lift))
		joints[from] = true
		joints[to] = true

	for stub: Array in stubs:
		var spot: RoadSpot = stub[0]
		var direction: int = stub[1]
		var to_border: bool = stub.size() > 2 and stub[2]
		var a := _flat(grid, spot.hex)
		var b := _flat(grid, spot.hex + HexGrid.DIRECTIONS[direction])
		var side := Vector2(b.y - a.y, a.x - b.x).normalized() * half
		# Out to the edge of the cell's flat core.
		var reach := 0.5 if to_border else minf(clampf(grid.core_size, 0.0, 1.0) * 0.5, 0.42)
		for i in FLAT_STEPS:
			var p0 := a.lerp(b, reach * i / FLAT_STEPS)
			var p1 := a.lerp(b, reach * (i + 1) / FLAT_STEPS)
			_add_quad(vertices, colors, indices, ladder_color if spot.deck else color,
					_on_spot(grid, p0 - side, spot, lift), _on_spot(grid, p0 + side, spot, lift),
					_on_spot(grid, p1 + side, spot, lift), _on_spot(grid, p1 - side, spot, lift))
		joints[spot] = true

	# A hexagon at every centre fills the gaps where segments meet at an angle.
	for spot: RoadSpot in joints:
		var center := _flat(grid, spot.hex)
		var joint_color := ladder_color if spot.deck else color
		var first := vertices.size()
		vertices.append(_on_spot(grid, center, spot, lift))
		colors.append(joint_color)
		for corner in 6:
			var angle := corner * PI / 3.0
			vertices.append(_on_spot(grid, center + Vector2(cos(angle), sin(angle)) * half,
					spot, lift))
			colors.append(joint_color)
		for corner in 6:
			indices.append_array([first, first + 1 + corner, first + 1 + (corner + 1) % 6])

	var mesh := ArrayMesh.new()
	if indices.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _flat(grid: HexGrid, hex: Vector2i) -> Vector2:
	var center := grid.axial_to_world(hex)
	return Vector2(center.x, center.z)


## A point on `spot`'s road at map-space X/Z `point`, `lift` above it.
static func _on_spot(grid: HexGrid, point: Vector2, spot: RoadSpot, lift: float) -> Vector3:
	return Vector3(point.x, spot.height(grid, point) + lift, point.y)


## `point`, beside the line point `along` of the segment from `from` to `to`,
## at that line point's height, `lift` above it.
static func _on_line(grid: HexGrid, from: RoadSpot, to: RoadSpot, point: Vector2,
		along: LinePoint, lift: float) -> Vector3:
	return Vector3(point.x, height_at(grid, from, to, point, along.blend) + lift, point.y)


## Two triangles in one colour. The road material draws both sides, so winding
## does not matter.
static func _add_quad(vertices: PackedVector3Array, colors: PackedColorArray,
		indices: PackedInt32Array, color: Color, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3) -> void:
	var first := vertices.size()
	vertices.append_array([a, b, c, d])
	for i in 4:
		colors.append(color)
	indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
