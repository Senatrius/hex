class_name TollBooth
extends Landmark
## Enemies pay to walk past: every so many of them drop some gold, each
## enemy counting once.

@export var gold: int = 1
@export_range(1, 50) var enemies_per_payment: int = 4
@export var color := Color(1.0, 0.85, 0.35)
## Goes up a little for everyone who pays. Optional.
@export var barrier: Node3D

## Who has gone past this wave (enemy instance ids), and how many since the
## last payment.
var _passed: Dictionary[int, bool] = {}
var _count := 0


func _ready() -> void:
	super()
	system.wave_spawner.wave_finished.connect(func(_wave: int) -> void: _passed.clear())


func _physics_process(_delta: float) -> void:
	for enemy in passing():
		if _passed.has(enemy.get_instance_id()):
			continue
		_passed[enemy.get_instance_id()] = true
		_count += 1
		if _count >= enemies_per_payment:
			_count = 0
			_pay(enemy)


func _pay(enemy: Enemy) -> void:
	var treasury := system.wave_spawner.treasury
	if treasury == null:
		return
	treasury.earn(gold)
	FloatingText.pop(system, "+%d" % gold, enemy.aim_point(), color, system.map().grid.hex_size)
	if barrier != null:
		var tween := create_tween()
		tween.tween_property(barrier, "rotation:z", 1.2, 0.15)
		tween.tween_property(barrier, "rotation:z", 0.0, 0.6)
