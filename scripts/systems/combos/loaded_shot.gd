class_name LoadedShot
extends JoinedCombo

## How many times as long the liquid lasts, to bridge the sniper's long
## reload.
@export var lasting: float = 2.0

var _tracer_before: Color


func _ready() -> void:
	_tracer_before = (weapon as SniperTower).tracer_color
	super()
	weapon.struck.connect(_on_struck)
	helper.set_outside_changes(SOURCE, [change(&"wear_seconds", StatChange.Op.MULTIPLY, lasting)])


func changes() -> Array[StatChange]:
	return [change(&"extra_reach", StatChange.Op.ADD, helper.extra_reach)]


func facts() -> Array[PackedStringArray]:
	var sprayer := helper as SprayerTower
	return [
		["Loaded with", sprayer.liquid.display_name.to_lower()],
		["Lasts", "%s s" % ChargedCombo._short(sprayer.wear_seconds * (1.0 if is_inside_tree() else lasting))],
	]


func _change_weapon() -> void:
	super()
	(weapon as SniperTower).tracer_color = (helper as SprayerTower).liquid.color


func _on_struck(enemy: Enemy) -> void:
	if enemy.is_alive():
		(helper as SprayerTower).douse(enemy, (helper as SprayerTower).flow)


func _release(sniper: Tower) -> void:
	if sniper.struck.is_connected(_on_struck):
		sniper.struck.disconnect(_on_struck)
		(sniper as SniperTower).tracer_color = _tracer_before
	if is_instance_valid(helper):
		helper.set_outside_changes(SOURCE, [] as Array[StatChange])
