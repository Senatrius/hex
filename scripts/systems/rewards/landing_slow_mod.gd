class_name LandingSlowMod
extends TowerMod

## Speed while slowed, as a share of normal. 0 holds them in place.
@export_range(0.0, 1.0, 0.05) var factor: float = 0.0
@export var seconds: float = 0.75
## Radius around the landing point that is hit, in cells.
@export var radius_cells: float = 0.35


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	for enemy in Enemy.near(point, radius_cells * tower.cell_length):
		enemy.slow(factor, seconds)
