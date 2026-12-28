class_name IronPost
extends RoadWork
## An iron post beside the road: arrows that hit someone near it glance off and
## fly on to others. It lends every arrow tower a RicochetMod while it stands.

## How near it that works, in cells.
@export var works_within: float = 1.5
@export_range(1, 6) var bounces: int = 2
@export var bounce_cells: float = 2.0
@export_range(0.1, 1.0, 0.05) var damage_share: float = 0.5

var _mod := RicochetMod.new()


func _ready() -> void:
	_mod.radius = works_within * cell_length()
	_mod.bounces = bounces
	_mod.bounce_reach = bounce_cells * cell_length()
	_mod.damage_share = damage_share
	system.tower_builder.tower_built.connect(_lend)
	for tower: Tower in system.tower_builder.towers.values():
		_lend(tower)


func _exit_tree() -> void:
	for tower: Tower in system.tower_builder.towers.values():
		tower.remove_mod(_mod)


func _physics_process(_delta: float) -> void:
	# The road may have been laid differently since, and moved it.
	_mod.at = global_position


func _lend(tower: Tower) -> void:
	if kind.towers.any(func(scene: PackedScene) -> bool: return scene.resource_path == tower.scene_file_path) \
			and not tower.mods.has(_mod):
		tower.add_mod(_mod)
