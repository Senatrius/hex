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


## The look of such bands: vertex colours, over the ground on the board and the
## strategy map.
static func material() -> MarkMaterial:
	var look := MarkMaterial.new()
	look.use_vertex_colors(true)
	return look
