class_name JoinedCombo
extends ComboEffect

const SOURCE := &"combo"

## Whether the core is the one that stops working for the other. Otherwise the
## other does.
@export var core_rests: bool = false
## Stretched between the two towers: one unit long along Z, its middle at the
## origin.
@export var link: Node3D

var weapon: Tower:
	get:
		return formation.feeders[0] if core_rests else formation.core
var helper: Tower:
	get:
		return formation.core if core_rests else formation.feeders[0]


func _ready() -> void:
	helper.dormant = true
	for tower in formation.members():
		tower.levelled_up.connect(_change_weapon)
	_change_weapon()
	if link != null:
		var along := helper.global_position - weapon.global_position
		link.global_transform = Transform3D(Basis(Vector3.UP.cross(along).normalized() * weapon.cell_length,
				Vector3.UP * weapon.cell_length, along), weapon.global_position + along * 0.5)


func changes() -> Array[StatChange]:
	return []


func _change_weapon() -> void:
	weapon.set_outside_changes(SOURCE, changes())


func _stop() -> void:
	set_physics_process(false)
	visible = false
	if is_instance_valid(helper) and not helper.is_queued_for_deletion():
		helper.dormant = false
	for tower in formation.members():
		if is_instance_valid(tower) and tower.levelled_up.is_connected(_change_weapon):
			tower.levelled_up.disconnect(_change_weapon)
	if is_instance_valid(weapon):
		weapon.set_outside_changes(SOURCE, [] as Array[StatChange])
		_release(weapon)


func _release(_weapon: Tower) -> void:
	pass


static func change(property: StringName, op: StatChange.Op, amount: float) -> StatChange:
	var made := StatChange.new()
	made.property = property
	made.op = op
	made.amount = amount
	return made


static func percent(factor: float) -> String:
	return "%+d%%" % roundi((factor - 1.0) * 100.0)
