class_name OilSeep
extends Landmark
## Oil on the road next to it: enemies walk out covered, and any fire sets
## them alight.

@export var liquid: Liquid
## Seconds it takes to wear off once they have left it.
@export var wear_seconds: float = 8.0
## How hot it burns: damage per second as a share of a grunt's health in that
## wave, so it counts as much in late waves.
@export_range(0.0, 1.0, 0.01) var burn_share: float = 0.06
@export_range(0.0, 1.0, 0.05) var puddle_opacity: float = 0.6
@export_range(0.3, 1.0, 0.05) var puddle_size: float = 0.75

var _spray := Spray.new()
var _puddles: MultiMeshInstance3D


func _physics_process(delta: float) -> void:
	var under := passing()
	if under.is_empty():
		return
	_spray.liquid = liquid
	_spray.wear_seconds = wear_seconds
	var spawner := system.wave_spawner
	_spray.burn_dps = burn_share * spawner.balance.stat_of(spawner.enemy_scene, &"max_health") \
			* spawner.health_factor(maxi(spawner.wave, 1))
	for enemy in under:
		enemy.coat(_spray, _spray.share_in(delta))


func _road_changed() -> void:
	if _puddles != null:
		_puddles.free()
		_puddles = null
	if not awake or liquid == null:
		return
	var hexes: Array[Vector2i] = []
	hexes.assign(road_hexes.keys())
	_puddles = Puddles.build(system.map().grid, system.map().global_transform, hexes,
			Color(liquid.color, puddle_opacity), puddle_size)
	add_child(_puddles)
	_puddles.global_transform = Transform3D.IDENTITY
