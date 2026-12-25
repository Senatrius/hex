class_name ChargedCombo
extends ComboEffect
## A combo that builds up to one big event: it charges while there are enemies
## on the map, shows how far it is, and lets go once it is full and has
## something worth it. Its towers keep working. Each such combo extends this
## and overrides the hooks at the end.

## Seconds to charge from empty.
@export var charge_seconds: float = 20.0
## Enemies it waits for once it is full, and the seconds after which any one
## will do.
@export var wanted_targets: int = 3
@export var patience: float = 3.0

## How charged it is, 0 to 1.
var charge := 0.0
var _waited := 0.0


func _process(delta: float) -> void:
	if get_tree().get_first_node_in_group(Enemy.GROUP) != null:
		charge = minf(charge + delta / charge_seconds, 1.0)
		if charge >= 1.0:
			_waited += delta
			var count := targets().size()
			if count >= wanted_targets or (count > 0 and _waited >= patience):
				charge = 0.0
				_waited = 0.0
				triggered.emit()
				_let_go()
	_show_charge(delta)


func _stop() -> void:
	set_process(false)


## What the towers of `towers` do together in a second, going by their stats.
static func damage_per_second(towers: Array[Tower]) -> float:
	var total := 0.0
	for tower in towers:
		total += tower.damage / maxf(tower.fire_interval, 0.01)
	return total


## The enemies the event would hit now.
func targets() -> Array[Enemy]:
	return []


## The big event.
func _let_go() -> void:
	pass


## Called every frame, to show how charged it is.
func _show_charge(_delta: float) -> void:
	pass
