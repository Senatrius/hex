class_name PierceMod
extends TowerMod
## Shots don't stop at their target: from where each lands, a PiercingBolt flies
## on in the same direction (seen from above) for a few more cells, hitting
## every enemy it passes once. Rewards long straight roads.

## The bolt that flies on (a scene with a PiercingBolt root).
@export var scene: PackedScene
## How far it flies on, in cells.
@export_range(0.5, 10.0, 0.5) var extra_cells: float = 4.0
## Its damage, as a share of the tower's.
@export_range(0.1, 2.0, 0.05) var damage_factor: float = 1.0


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if scene == null or not tower.is_inside_tree():
		return
	var direction := point - tower.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.0001:
		return
	var bolt := scene.instantiate() as PiercingBolt
	bolt.cell_length = tower.cell_length
	bolt.damage = tower.damage * damage_factor
	bolt.tower_level = tower.level
	bolt.direction = direction.normalized()
	bolt.reach = extra_cells * tower.cell_length
	tower.get_parent().add_child(bolt)
	bolt.global_position = point
