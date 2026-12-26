class_name Landmark
extends Node3D
## Something on the map that works for the player for as long as road runs next
## to it: it is asleep (grey) until then. LandmarkSystem places it and says
## when it wakes; the subclasses do the work. Model it with a hex whose corners
## are 1 unit from the middle, standing on the ground at the origin.

## What it does, in one line, for the player.
@export var summary: String = ""
## How far its work reaches, in hexes.
@export_range(1, 8) var reach: int = 1
## How far it sees through smoke while awake, in hexes (see AshSmoke). 0: not.
@export_range(0, 12) var sight: int = 0

@export_group("Look")
## Laid over its meshes while it sleeps.
@export var asleep_overlay: Material = preload("res://resources/landmarks/asleep.tres")
## Laid over them while the held piece of road would wake it.
@export var waking_overlay: Material = preload("res://resources/landmarks/waking.tres")
## Only shown while it is awake: lights, sparks, smoke.
@export var awake_only: Array[Node3D] = []
@export_group("")

## Set by LandmarkSystem before it enters the tree.
var system: LandmarkSystem
var hex := HexGrid.NO_HEX
var title := ""

var awake := false
## The road hexes its work reaches.
var road_hexes: Dictionary[Vector2i, bool] = {}

var _meshes: Array[MeshInstance3D] = []
var _tempted := false


func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(node)
	_update_look()


## Tells it the road changed: whether it is awake now, and the road hexes in
## its reach.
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


## Shows whether the held piece of road would wake it.
func set_tempted(on: bool) -> void:
	if _tempted != on:
		_tempted = on
		_update_look()


func is_tempted() -> bool:
	return _tempted and not awake


## What its label says while the held piece of road would wake it.
func tempt_text() -> String:
	return "Wakes up: " + summary


## What its label says under its name while it is pointed at.
func hover_text() -> String:
	return summary if awake else summary + "\nAsleep: run the road past it."


## Width of a cell (between two neighbours' middles), in global space.
func cell_length() -> float:
	return HexGrid.SQRT3 * system.map().grid.hex_size


## Living enemies on the ground on the road in its reach.
func passing() -> Array[Enemy]:
	var found: Array[Enemy] = []
	if not awake:
		return found
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.flying and road_hexes.has(enemy.cell):
			found.append(enemy)
	return found


## Its state or the road in its reach changed. For subclasses.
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
