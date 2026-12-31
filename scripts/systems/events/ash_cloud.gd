class_name AshCloud
extends IslandEvent

@export_category("Rule")
## Of a bank, and of the clear air behind it, in hexes.
@export_range(1, 30) var thickness: int = 6
@export_range(1, 60) var gap: int = 12
## Hexes per second.
@export_range(0.05, 5.0, 0.05) var speed: float = 0.6
## How far from the road the first one starts, in hexes.
@export_range(0, 20) var head_start: int = 3

var _along: Dictionary[Vector2i, int] = {}
var _front := 0.0


func _start(_at_once: bool) -> void:
	var map := events.smoke.map
	var dice := hash([events.wave_spawner.wave, map.sites.size(), map.grid.heights.size()])
	var wind := _on_plane(map, HexGrid.DIRECTIONS[posmod(dice, 6)]) - _on_plane(map, Vector2i.ZERO)
	_along.clear()
	for hex in events.smoke.covered_hexes():
		_along[hex] = floori(_on_plane(map, hex).dot(wind) / wind.length_squared())
	var road := events.wave_spawner.road_builder.network
	var first := INF
	for hex: Vector2i in road.road_cells() + [road.camp]:
		first = minf(first, _on_plane(map, hex).dot(wind) / wind.length_squared())
	_front = floorf(first) - head_start
	events.smoke.erupt()
	_drift()


func _stop() -> void:
	events.smoke.set_cloud({})


func _physics_process(delta: float) -> void:
	if not is_on:
		return
	var before := floori(_front)
	_front += speed * delta
	if floori(_front) != before:
		_drift()


func _drift() -> void:
	var cloud: Dictionary[Vector2i, bool] = {}
	var front := floori(_front)
	for hex in _along:
		var behind := front - _along[hex]
		if behind >= 0 and behind % (thickness + gap) < thickness:
			cloud[hex] = true
	events.smoke.set_cloud(cloud)


static func _on_plane(map: MapGenerator, hex: Vector2i) -> Vector2:
	var at := map.grid.axial_to_world(hex)
	return Vector2(at.x, at.z)
