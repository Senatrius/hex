class_name Dragnet
extends JoinedCombo

## What the cannon's damage is multiplied by.
@export var damage_factor: float = 0.4
## How many times as often it shoots.
@export var rate_factor: float = 1.4
## Seconds longer the net holds them.
@export var longer_hold: float = 0.5
## How far it drags them together from, as a multiple of the shell's blast and
## the net put together.
@export var reach_factor: float = 1.3
## Lies over the heap.
@export var drape_scene: PackedScene = preload("res://scenes/net_drape.tscn")


func _ready() -> void:
	super()
	helper.set_outside_changes(SOURCE, [change(&"hold_seconds", StatChange.Op.ADD, longer_hold)])
	(weapon as CannonTower).shell_landed.connect(_on_landed)


func changes() -> Array[StatChange]:
	return [
		change(&"damage", StatChange.Op.MULTIPLY, damage_factor),
		change(&"fire_interval", StatChange.Op.DIVIDE, rate_factor),
		change(&"knock_cells", StatChange.Op.MULTIPLY, 0.0),
	]


func facts() -> Array[PackedStringArray]:
	return [
		["Drags together from", "%s hexes away" % ChargedCombo._short(_reach())],
		["Holds the heap for", "%s s" % ChargedCombo._short((helper as NetTower).hold_seconds + (0.0 if is_inside_tree() else longer_hold))],
		["Damage", percent(damage_factor)],
	]


func _reach() -> float:
	return (weapon.splash_cells + helper.splash_cells) * reach_factor


func _on_landed(point: Vector3) -> void:
	var caught := Enemy.near(point, _reach() * weapon.cell_length)
	var furthest := 0.0
	var heap := point
	for enemy in caught:
		if enemy.way_left() > furthest:
			furthest = enemy.way_left()
			heap = enemy.global_position
	for enemy in caught:
		if not caught.any(func(other: Enemy) -> bool: return other.cuts_nets):
			enemy.slide_back((furthest - enemy.way_left()) / weapon.cell_length)
	(helper as NetTower).drop_net(point, _reach())
	var drape := drape_scene.instantiate() as NetDrape
	drape.radius = helper.splash_cells * weapon.cell_length
	add_child(drape)
	drape.global_position = heap


func _release(cannon: Tower) -> void:
	if (cannon as CannonTower).shell_landed.is_connected(_on_landed):
		(cannon as CannonTower).shell_landed.disconnect(_on_landed)
	if is_instance_valid(helper):
		helper.set_outside_changes(SOURCE, [] as Array[StatChange])
