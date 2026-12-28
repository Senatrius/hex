class_name AlarmBell
extends RoadWork
## Rings when an enemy walks past: every net thrower near it throws a net there
## at once, on top of its usual ones. Then it needs a while.

@export var every: float = 8.0
## Hexes from which net throwers hear it.
@export_range(1, 8) var heard_within: int = 4
@export var bell: Node3D

var _wait := 0.0


func reset() -> void:
	super()
	_wait = 0.0


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		super(delta)


func _meet(enemy: Enemy) -> bool:
	if _wait > 0.0:
		return false
	var has_thrown := false
	for tower: Tower in system.tower_builder.towers.values():
		if tower is NetTower and HexGrid.distance(tower.cell, hex) <= heard_within:
			(tower as NetTower).throw_at(enemy)
			has_thrown = true
	if has_thrown:
		_wait = every
		_ring()
	return true


func _ring() -> void:
	if bell == null:
		return
	var tween := create_tween()
	for angle: float in [0.6, -0.5, 0.35, -0.2, 0.0]:
		tween.tween_property(bell, "rotation:z", angle, 0.12)
