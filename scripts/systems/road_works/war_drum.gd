class_name WarDrum
extends RoadWork
## Towers on the hexes touching it shoot faster.

@export var changes: Array[StatChange] = []
## What sprayers get instead: they spray all the time, so shooting more often
## would do nothing for them.
@export var sprayer_changes: Array[StatChange] = []
## Beats during a wave.
@export var skin: Node3D
@export var beat_seconds: float = 0.5

var _beat := 0.0


func changes_for(tower: Tower) -> Array[StatChange]:
	return sprayer_changes if tower is SprayerTower else changes


func _physics_process(delta: float) -> void:
	if skin == null or not system.wave_spawner.running:
		return
	_beat -= delta
	if _beat <= 0.0:
		_beat = beat_seconds
		var tween := create_tween()
		tween.tween_property(skin, "scale", Vector3(1.12, 0.8, 1.12), 0.06)
		tween.tween_property(skin, "scale", Vector3.ONE, 0.25) \
				.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
