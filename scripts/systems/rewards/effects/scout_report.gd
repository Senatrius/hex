class_name ScoutReport
extends RewardEffect
## Scouts: between waves, a label over every spawn point says how many enemies
## the next wave sends from there, and how many of them are raiders (see
## WaveSpawner.forecast()). A besieged settlement's garrison comes on top; its
## own label already says how many.

## How high the labels float above the road, in hex sizes.
@export var height: float = 0.55
@export var font_size: int = 40
## How big the text is at each zoom.
@export var label_scale: ZoomScale = preload("res://resources/zoom_scales/report_label.tres")
@export var color: Color = Color(1.0, 0.85, 0.55)

var _labels: Node3D
var _scaler: ZoomScaler


func _ready() -> void:
	_labels = Node3D.new()
	_labels.name = "Labels"
	add_child(_labels)
	_scaler = ZoomScaler.new(label_scale)
	add_child(_scaler)
	var builder := system.road_builder()
	builder.road_changed.connect(refresh)
	system.wave_spawner.wave_started.connect(func(_wave: int) -> void: refresh())
	system.wave_spawner.wave_finished.connect(func(_wave: int) -> void: refresh())
	refresh()


## Redraws the labels: shown between waves, hidden during one.
func refresh() -> void:
	for label in _labels.get_children():
		label.queue_free()
	var spawner := system.wave_spawner
	if spawner.running:
		return
	var map := system.road_builder().map
	var grid := map.grid
	var road := system.road_builder().network
	var forecast := spawner.forecast()
	var raiders := spawner.forecast_raiders()
	for hex in forecast:
		var label := Label3D.new()
		label.text = "%d coming" % forecast[hex]
		var raider_count: int = raiders.get(hex, 0)
		if raider_count > 0:
			label.text += "\n%d raider%s" % [raider_count, "" if raider_count == 1 else "s"]
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		# Also on the strategy map, over its tokens.
		label.layers |= ZoomScale.MAP_LAYER
		label.render_priority = 20
		label.outline_render_priority = 19
		label.font_size = font_size
		label.outline_size = roundi(font_size / 4.0)
		label.modulate = color
		label.pixel_size = 0.008 * grid.hex_size
		var spot := grid.axial_to_world(hex)
		# Over the road there: on a bridge deck if that's where the end is.
		var road_cell: RoadSpot = road.get_cell(hex) if road != null else null
		if road_cell == null:
			road_cell = RoadMesh.ground(grid, hex)
		spot.y = road_cell.height(grid, Vector2(spot.x, spot.z)) + height * grid.hex_size
		_labels.add_child(label)
		label.global_position = map.global_transform * spot
		_scaler.track(label, Vector3.ZERO, ZoomScaler.Mode.LABEL)
