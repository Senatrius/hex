class_name LightningRod
extends Node3D

const GROUP := &"lightning_rods"

## Hexes from which towers strike it, whatever their own reach.
@export_range(1, 8) var draws_within: int = 4
## How close to its foot an enemy must be, in cells.
@export_range(0.5, 4.0, 0.1) var close_cells: float = 1.5
@export_range(0, 10) var more_jumps: int = 2

var hex := HexGrid.NO_HEX
var foot := Vector3.ZERO
var cell_length := 1.0


func _ready() -> void:
	add_to_group(GROUP)


func draws_from(tower_hex: Vector2i) -> bool:
	return hex != HexGrid.NO_HEX and HexGrid.distance(tower_hex, hex) <= draws_within


func is_close(enemy: Enemy) -> bool:
	return _away(enemy) <= close_cells * cell_length


func nearest_enemy() -> Enemy:
	var best: Enemy = null
	for enemy in Enemy.all():
		if is_close(enemy) \
				and (best == null or _away(enemy) < _away(best)):
			best = enemy
	return best


func _away(enemy: Enemy) -> float:
	var gap := enemy.global_position - foot
	return Vector2(gap.x, gap.z).length()
