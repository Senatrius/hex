class_name LandingEffectMod
extends TowerMod
## Leaves something where each shot lands, such as burning ground. The scene is
## added next to the tower (so it doesn't move with it) at the landing point.
## If it has a `cell_length` property, it gets the tower's, to size itself in
## cells, and `source` its tally, to credit it with what it does.

@export var scene: PackedScene


func on_shot_landed(tower: Tower, point: Vector3) -> void:
	if scene == null or not tower.is_inside_tree():
		return
	var effect := scene.instantiate() as Node3D
	if "cell_length" in effect:
		effect.cell_length = tower.cell_length
	if "source" in effect:
		effect.source = tower.tally
	tower.get_parent().add_child(effect)
	effect.global_position = point
