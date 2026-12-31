class_name TowerTally
extends RefCounted

var level := 1
var total_damage := 0.0
var kills := 0
var wave_damage := 0.0
var wave_seconds := 0.0

var _last_average := 0.0


func record(damage: float) -> void:
	total_damage += damage
	wave_damage += damage


func shot(seconds: float) -> void:
	wave_seconds += seconds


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
