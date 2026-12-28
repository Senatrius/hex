class_name TippingBarrel
extends RoadWork
## A big barrel over the road that a sprayer near it keeps full. It tips over
## whoever comes first and everyone round them, and covers them at once.

## Hexes from which a sprayer fills it.
@export_range(1, 8) var filled_within: int = 4
@export var every: float = 8.0
@export var spill_cells: float = 0.9
## What tips over, and the liquid in it.
@export var barrel: Node3D
@export var liquid: MeshInstance3D

var _wait := 0.0


func reset() -> void:
	super()
	_wait = 0.0


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		super(delta)


func _meet(first: Enemy) -> bool:
	var sprayer := _find_sprayer()
	if _wait > 0.0 or sprayer == null:
		return false
	_wait = every
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.flying \
				and enemy.global_position.distance_to(first.global_position) <= spill_cells * cell_length():
			sprayer.douse(enemy)
	_tip(sprayer.liquid.color)
	return true


## The nearest sprayer that can fill it, or null.
func _find_sprayer() -> SprayerTower:
	var best: SprayerTower = null
	for tower: Tower in system.tower_builder.towers.values():
		var sprayer := tower as SprayerTower
		if sprayer != null and not sprayer.is_out() and HexGrid.distance(sprayer.cell, hex) <= filled_within \
				and (best == null or HexGrid.distance(sprayer.cell, hex) < HexGrid.distance(best.cell, hex)):
			best = sprayer
	return best


func _tip(color: Color) -> void:
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	liquid.material_override = look
	var tween := create_tween()
	tween.tween_property(barrel, "rotation:x", 1.9, 0.18)
	tween.tween_property(barrel, "rotation:x", 0.0, 1.2).set_delay(0.6)
	liquid.scale = Vector3(0.1, 1.0, 0.1)
	liquid.visible = true
	tween.parallel().tween_property(liquid, "scale", Vector3.ONE, 0.25)
	tween.tween_callback(liquid.hide)
