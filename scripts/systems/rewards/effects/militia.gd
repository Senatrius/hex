class_name Militia
extends RewardEffect

## Seconds the road is held.
@export var hold_seconds: float = 3.0
## How high the "Militia!" call floats above the settlement, in hex sizes.
@export var label_height: float = 0.9
## How big the text is at each zoom.
@export var label_scale: ZoomScale = preload("res://resources/zoom_scales/label.tres")
@export var label_color: Color = Color(0.7, 0.85, 1.0)

var _holding: Dictionary[int, float] = {}
var _scaler: ZoomScaler


func _ready() -> void:
	_scaler = ZoomScaler.new(label_scale)
	add_child(_scaler)
	system.wave_spawner.wave_started.connect(func(_wave: int) -> void: _holding.clear())


func _physics_process(delta: float) -> void:
	var builder := system.road_builder()
	var road := builder.network
	if road == null or not system.wave_spawner.running:
		return
	var grid := builder.map.grid
	for index in road.captured:
		var site := road.sites[index]
		if site.is_capital():
			continue
		var left: float = _holding.get(index, -1.0)
		if _holding.has(index) and left <= 0.0:
			continue
		var there := Enemy.on_hexes(WallArchers.covered_cells(site, grid))
		if not _holding.has(index):
			if there.is_empty():
				continue
			left = hold_seconds
			_call_out(site, builder.map)
		left -= delta
		_holding[index] = left
		for enemy in there:
			enemy.slow(0.0, maxf(left, 0.0))


func _call_out(site: MapSite, map: MapGenerator) -> void:
	var grid := map.grid
	var label := FloatingText.make("Militia!", label_color, grid.hex_size)
	var spot := site.centre(grid)
	spot.y = grid.surface_y(Vector2(spot.x, spot.z), grid.get_height(site.anchor())) \
			+ label_height * grid.hex_size
	add_child(label)
	label.global_position = map.global_transform * spot
	_scaler.track(label, Vector3.ZERO, ZoomScaler.Mode.LABEL)
	get_tree().create_timer(hold_seconds).timeout.connect(label.queue_free)
