class_name BarricadeCrew
extends RewardEffect
## Before each wave the player may close some open ends of the road (see
## WaveSpawner.close_end()): click one, then the button. They open again after
## the wave.

@export_range(1, 5) var ends: int = 1
@export var color: Color = Color(0.75, 0.6, 0.42)
## How big the word over a closed end is at each zoom.
@export var label_scale: ZoomScale = preload("res://resources/zoom_scales/report_label.tres")

var _marks: Node3D
var _scaler: ZoomScaler


func _ready() -> void:
	_marks = Node3D.new()
	_marks.name = "ClosedEnds"
	add_child(_marks)
	_scaler = ZoomScaler.new(label_scale)
	add_child(_scaler)
	system.wave_spawner.max_closed_ends += ends
	system.wave_spawner.closed_ends_changed.connect(_draw_marks)


func stop() -> void:
	system.wave_spawner.max_closed_ends -= ends


## A beam across every closed end, with a word over it.
func _draw_marks() -> void:
	for mark in _marks.get_children():
		mark.queue_free()
	var map := system.road_builder().map
	var size := map.grid.hex_size
	for exit in system.road_builder().network.open_exits():
		if not system.wave_spawner.is_closed(exit):
			continue
		var here := map.grid.axial_to_world(exit.cell)
		var there := map.grid.axial_to_world(exit.target)
		var at := here.lerp(there, 0.4)
		at.y = exit.node.height(map.grid, Vector2(at.x, at.z))
		var beam := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.22, 0.14) * size
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		box.material = material
		beam.mesh = box
		_marks.add_child(beam)
		var ahead := Vector3(there.x - here.x, 0.0, there.z - here.z)
		beam.global_transform = map.global_transform \
				* Transform3D(Basis.looking_at(ahead), at + Vector3.UP * 0.11 * size)
		var label := Label3D.new()
		label.text = "Closed"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		# Also on the strategy map, over its tokens.
		label.layers |= ZoomScale.MAP_LAYER
		label.render_priority = 20
		label.outline_render_priority = 19
		label.font_size = 40
		label.outline_size = 10
		label.pixel_size = 0.008 * size
		label.modulate = color.lightened(0.3)
		_marks.add_child(label)
		label.global_position = map.global_transform * (at + Vector3.UP * 0.55 * size)
		_scaler.track(label, Vector3.ZERO, ZoomScaler.Mode.LABEL)
