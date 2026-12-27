class_name HexBand
extends RefCounted
## Draws a flat band just inside a hex's border, to mark where things can go.


## Adds the band round `hex` to `st`, in map space, `width` of a hex wide and
## `lift` above the ground.
static func add(st: SurfaceTool, grid: HexGrid, hex: Vector2i, width: float, lift: float) -> void:
	var band := width * grid.hex_size * ZoomScale.line_scale()
	var world := grid.axial_to_world(hex)
	var centre := Vector2(world.x, world.z)
	var y := grid.road_y(centre, grid.get_height(hex)) + lift
	var corners := grid.corners_2d(hex)
	for k in 6:
		var a := corners[k]
		var b := corners[(k + 1) % 6]
		var c := b + (centre - b).limit_length(band)
		var d := a + (centre - a).limit_length(band)
		for point: Vector2 in [a, b, c, a, c, d]:
			st.add_vertex(Vector3(point.x, y, point.y))


## Adds one band round all of `hexes` together, where they end.
static func add_outline(st: SurfaceTool, grid: HexGrid, hexes: Array[Vector2i], width: float, lift: float) -> void:
	var band := width * grid.hex_size * ZoomScale.line_scale()
	for hex in hexes:
		var world := grid.axial_to_world(hex)
		var centre := Vector2(world.x, world.z)
		var y := grid.road_y(centre, grid.get_height(hex)) + lift
		var corners := grid.corners_2d(hex)
		for k in 6:
			if hexes.has(hex + HexGrid.DIRECTIONS[k]):
				continue
			var a := corners[k]
			var b := corners[(k + 1) % 6]
			# The inside turns towards the middle, or where the outline goes on
			# along the next hex, on the edge between the two.
			var to_a := corners[(k + 5) % 6] if hexes.has(hex + HexGrid.DIRECTIONS[(k + 5) % 6]) else centre
			var to_b := corners[(k + 2) % 6] if hexes.has(hex + HexGrid.DIRECTIONS[(k + 1) % 6]) else centre
			var in_a := a + (to_a - a).limit_length(band)
			var in_b := b + (to_b - b).limit_length(band)
			for point: Vector2 in [a, b, in_b, a, in_b, in_a]:
				st.add_vertex(Vector3(point.x, y, point.y))


## The look of such bands: vertex colours, over the ground on the board and the
## strategy map.
static func material() -> MarkMaterial:
	var look := MarkMaterial.new()
	look.use_vertex_colors(true)
	return look
