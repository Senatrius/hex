class_name Landmark
extends Node3D

## What it does, in one line, for the player.
@export var summary: String = ""
## How far its work reaches, in hexes.
@export_range(1, 8) var reach: int = 1
## How far it clears smoke and lights up the dark while awake, in hexes (see
## Veil). 0: not.
@export_range(0, 12) var sight: int = 0

@export_group("Look")
## Laid over its meshes while it sleeps.
@export var asleep_overlay: Material = preload("res://resources/landmarks/asleep.tres")
## Laid over them while the held piece of road would wake it.
@export var waking_overlay: Material = preload("res://resources/landmarks/waking.tres")
## Only shown while it is awake: lights, sparks, smoke.
@export var awake_only: Array[Node3D] = []
@export_group("")

var system: LandmarkSystem
var hex := HexGrid.NO_HEX
var title := ""

var awake := false
var road_hexes: Dictionary[Vector2i, bool] = {}

var _meshes: Array[MeshInstance3D] = []
var _tempted := false


func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node)
	_update_look()


func is_woken_by(road: Array[Vector2i]) -> bool:
	return road.any(func(cell: Vector2i) -> bool: return HexGrid.distance(cell, hex) == 1)


func is_tempted_by(planned: Array[Vector2i]) -> bool:
	return is_woken_by(planned)


func set_road(is_awake: bool, hexes: Dictionary[Vector2i, bool]) -> void:
	var woke := is_awake and not awake
	var changed := is_awake != awake or hexes != road_hexes
	awake = is_awake
	road_hexes = hexes
	if not changed:
		return
	_update_look()
	_road_changed()
	if woke:
		_bounce()


func set_tempted(on: bool) -> void:
	if _tempted != on:
		_tempted = on
		_update_look()


func is_tempted() -> bool:
	return _tempted and not awake


func tempt_text() -> String:
	return "Wakes up: " + summary


func hover_text() -> String:
	return summary if awake else summary + "\nAsleep: run the road past it."


func cell_length() -> float:
	return HexGrid.SQRT3 * system.map().grid.hex_size


func passing() -> Array[Enemy]:
	if not awake:
		return []
	return Enemy.on_hexes(road_hexes).filter(func(enemy: Enemy) -> bool: return not enemy.flying)


func _road_changed() -> void:
	pass


func _update_look() -> void:
	var overlay: Material = null
	if not awake:
		overlay = waking_overlay if _tempted else asleep_overlay
	for mesh in _meshes:
		mesh.material_overlay = overlay
	for node in awake_only:
		node.visible = awake


func _bounce() -> void:
	var size := scale
	var tween := create_tween()
	tween.tween_property(self, "scale", size * Vector3(1.15, 1.3, 1.15), 0.15) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", size, 0.5) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
