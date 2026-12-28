class_name Cooperage
extends RewardEffect
## An enemy that dies with a sprayer's liquid on it bursts: everyone near it
## gets a good part of a full cover of the same.

## The dead one must have been covered at least this far.
@export_range(0.0, 1.0, 0.05) var covered_from: float = 0.3
## The share of a full cover the others get.
@export_range(0.0, 1.0, 0.05) var share: float = 0.6
@export var radius_cells: float = 1.2
@export var burst_scene: PackedScene = preload("res://scenes/impact.tscn")


func _ready() -> void:
	system.wave_spawner.enemy_spawned.connect(_watch)
	for enemy in enemies():
		_watch(enemy)


func _watch(enemy: Enemy) -> void:
	enemy.died.connect(_on_died)


func _on_died(dead: Enemy) -> void:
	var coating := dead.coating
	if coating == null or coating.liquid == null or coating.amount < covered_from:
		return
	var spray := coating.spray
	var radius := radius_cells * HexGrid.SQRT3 * system.road_builder().map.grid.hex_size
	for enemy in enemies():
		if enemy != dead and not enemy.flying \
				and enemy.global_position.distance_to(dead.global_position) <= radius:
			enemy.coat(spray, share)
	var burst := burst_scene.instantiate() as Impact
	burst.radius = radius
	burst.color = spray.liquid.color
	add_child(burst)
	burst.global_position = dead.aim_point()
