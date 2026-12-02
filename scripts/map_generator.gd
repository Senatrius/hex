@tool
extends MultiMeshInstance3D

@export_category("Grid")
@export var grid_width: int = 30
@export var grid_height: int = 45
@export var hex_size: float = 0.5
@export var min_height: float = 0.0
@export var max_height: float = 5.0
@export var height_step: float = 1.0
@export var heightmap: Texture2D


var grid_heights: Dictionary
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	_generate_terrain()

@export_tool_button("Regenerate map")
var regen = _generate_terrain

func _generate_terrain() -> void:
	if multimesh.mesh == null:
		printerr("Mesh not found")
		return

	if heightmap == null:
		printerr("Missing heightmap")
		return

	grid_heights.clear()

	var image: Image = heightmap.get_image()
	var image_width: int = image.get_width()
	var image_height: int = image.get_height()

	var horizontal_spacing: float = sqrt(3.0) * hex_size
	var vertical_spacing: float = 1.5 * hex_size

	var x_center = (grid_height - 1) * vertical_spacing * 0.5
	var z_center = ((grid_width - 1) + 0.5) * horizontal_spacing * 0.5

	var instance_index: int = 0

	multimesh.instance_count = grid_width * grid_height

	for row in range(grid_width):
		for col in range(grid_height):
			var u: float = 0.0 if grid_height <= 1 else float(col) / float(grid_height - 1)
			var v: float = 0.0 if grid_width  <= 1 else float(row) / float(grid_width  - 1)

			var px: int = clampi(roundi(u * float(image_width - 1)), 0, image_width - 1)
			var py: int = clampi(roundi(v * float(image_height - 1)), 0, image_height - 1)

			var pixel = image.get_pixel(px, py).r
			var height = clampi(roundi(pixel * max_height), 0, max_height)

			var z = float(col) * horizontal_spacing + float(row % 2) * horizontal_spacing * 0.5 - z_center
			var x = float(row) * vertical_spacing - x_center
			var y = min_height + height * height_step

			multimesh.set_instance_transform(instance_index, Transform3D(Basis(), Vector3(x, y, z)))

			var q = col - floori(float(row) / 2.0)
			var r = row

			if height > min_height:
				grid_heights[Vector2i(q, r)] = height

				instance_index += 1
