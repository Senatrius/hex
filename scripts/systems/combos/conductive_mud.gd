class_name ConductiveMud
extends ComboEffect
## Mud pit + chain lightning: the mud conducts. When a strike's chain hits an
## enemy standing in the mud, every other enemy in the mud is struck too (one
## jump's damage each), however far apart. The mud becomes the way to set up
## the chain.

var _mud: MudTower
var _chain: ChainTower


func _ready() -> void:
	_mud = formation.member(MudTower) as MudTower
	_chain = formation.member(ChainTower) as ChainTower
	_chain.chaining.connect(_on_chaining)


func _stop() -> void:
	if is_instance_valid(_chain) and _chain.chaining.is_connected(_on_chaining):
		_chain.chaining.disconnect(_on_chaining)


func _on_chaining(chain: Array[Enemy], extra: Array[Enemy]) -> void:
	if not chain.any(func(enemy: Enemy) -> bool: return _mud.is_in_mud(enemy)):
		return
	for enemy in _mud.in_mud():
		if not chain.has(enemy) and not extra.has(enemy):
			extra.append(enemy)
	triggered.emit()
