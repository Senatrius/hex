class_name FireArrows
extends ComboEffect
## Arrow tower + flamethrower: the arrow tower dips its arrows in the flame.
## Every enemy an arrow hits catches fire (see Enemy.ignite()), and the fire
## spreads to enemies on the same cell. Both towers keep shooting as before.

## The mod given to the arrow tower while the combo stands.
@export var mod: IgniteMod

var _arrows: Tower


func _ready() -> void:
	# The arrow tower is the one that isn't the flamethrower.
	for tower in formation.members():
		if not tower is FlameTower:
			_arrows = tower
			break
	_arrows.add_mod(mod)
	_arrows.fired.connect(_on_fired)


func _stop() -> void:
	if is_instance_valid(_arrows):
		_arrows.remove_mod(mod)
		if _arrows.fired.is_connected(_on_fired):
			_arrows.fired.disconnect(_on_fired)


func _on_fired() -> void:
	triggered.emit()
