class_name Chest
extends Landmark
## A treasure chest: opens for good when the road first runs past it (see
## LandmarkSystem.chest_opened and RoadWorks, which gives what is in it).

## Swings open.
@export var lid: Node3D
@export var open_angle: float = -1.9

var opened := false


func set_road(is_awake: bool, hexes: Dictionary[Vector2i, bool]) -> void:
	var opens := is_awake and not opened
	opened = opened or is_awake
	super(opened, hexes)
	if not opens:
		return
	if lid != null:
		var tween := create_tween()
		tween.tween_property(lid, "rotation:x", open_angle, 0.7) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	system.chest_opened.emit(self)


## Already opened in an earlier sitting: no swing, and nothing in it.
func set_opened() -> void:
	opened = true
	if lid != null:
		lid.rotation.x = open_angle


func tempt_text() -> String:
	return "Opens: " + summary


func hover_text() -> String:
	return "Opened." if opened else summary + "\nOpens when the road runs past it."
