class_name Ninepins
extends ComboEffect
## Net thrower + roller: when a net lands on the roller's stretch, those in it
## are held a little longer and the roller sends an extra boulder through them
## at once. Then it needs a rest. Both towers keep working.

## Seconds those in the net are held, enough for the boulder to reach them.
@export var hold_seconds: float = 1.6
## Seconds until the next extra boulder.
@export var rest_seconds: float = 7.0

var _net: NetTower
var _roller: RollerTower
var _rest_left := 0.0


func _ready() -> void:
	_net = formation.member(NetTower) as NetTower
	_roller = formation.member(RollerTower) as RollerTower
	_net.netted.connect(_on_netted)


func _process(delta: float) -> void:
	_rest_left = maxf(_rest_left - delta, 0.0)


func _on_netted(caught: Array[Enemy]) -> void:
	if _rest_left > 0.0:
		return
	var in_the_way := _roller.enemies_in_range().filter(
			func(enemy: Enemy) -> bool: return caught.has(enemy))
	if in_the_way.is_empty() or not _roller.roll_now():
		return
	for enemy: Enemy in in_the_way:
		enemy.slow(0.0, hold_seconds)
	_rest_left = rest_seconds
	triggered.emit()


func _stop() -> void:
	if is_instance_valid(_net) and _net.netted.is_connected(_on_netted):
		_net.netted.disconnect(_on_netted)
