class_name MarkMod
extends TowerMod

@export var seconds: float = 5.0
## What it takes, as a multiple of normal.
@export var exposure: float = 1.3
## Radius around the landing point that is marked, in cells.
@export var radius_cells: float = 0.15


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	for enemy in Enemy.near(point, radius_cells * tower.cell_length):
		enemy.mark(seconds)
		enemy.expose(exposure, seconds)
