class_name TowerTally
extends RefCounted
## What one tower has done: the damage that really got through, and its kills.
## Goes along with everything the tower shoots, lights or covers, so late
## arrows and burning count too, even after it is sold.

## The tower's level now (see Damage.level_factor()).
var level := 1
var total_damage := 0.0
var kills := 0
## Damage in the wave running, or in the last one between waves.
var wave_damage := 0.0
## How long it has been shooting in it, reloading included.
var wave_seconds := 0.0

## Its average in the wave before, shown until this one says anything.
var _last_average := 0.0


func record(damage: float) -> void:
	total_damage += damage
	wave_damage += damage


## It shot, and takes `seconds` to do it again.
func shot(seconds: float) -> void:
	wave_seconds += seconds


## Damage per second while it has something to shoot at.
func average_dps() -> float:
	return wave_damage / wave_seconds if wave_seconds > 0.0 else _last_average


func begin_wave() -> void:
	_last_average = average_dps()
	wave_damage = 0.0
	wave_seconds = 0.0


func save_state() -> Dictionary:
	return {"total": total_damage, "kills": kills, "wave": wave_damage, "average": average_dps()}


func load_state(state: Dictionary) -> void:
	total_damage = state["total"]
	kills = state["kills"]
	wave_damage = state["wave"]
	_last_average = state["average"]
