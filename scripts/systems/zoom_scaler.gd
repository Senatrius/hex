class_name ZoomScaler
extends Node
## Keeps some nodes at the size a ZoomScale gives them as the camera zooms.
## Make one with a ZoomScale, add it to the tree and track() the nodes.

enum Mode {
	## Resizes it, and moves it towards or away from the pivot.
	RESIZE,
	## Only moves it (particles and labels, which have sizes of their own).
	MOVE,
	## Changes a Label3D's text size or a Sprite3D's size, where it is.
	LABEL,
}


class Entry:
	var node: Node3D
	var mode: Mode
	var pivot: Vector3
	var position: Vector3
	var scale: Vector3
	var pixel_size := 0.0


var zoom_scale: ZoomScale
var _entries: Array[Entry] = []
var _applied := -1.0


func _init(p_zoom_scale: ZoomScale = null) -> void:
	name = "ZoomScaler"
	zoom_scale = p_zoom_scale


func factor() -> float:
	return zoom_scale.factor() if zoom_scale != null else 1.0


## Resizes `node` from now on. What it is like now is its size at scale 1.
## `pivot` (in its parent's space) is the point that stays put, such as the
## ground under it. Track a node again after moving or resizing it.
func track(node: Node3D, pivot := Vector3.ZERO, mode := Mode.RESIZE) -> void:
	var entry := Entry.new()
	entry.node = node
	entry.mode = mode
	entry.pivot = pivot
	entry.position = node.position
	entry.scale = node.scale
	if mode == Mode.LABEL:
		entry.pixel_size = node.get(&"pixel_size")
	_entries = _entries.filter(func(other: Entry) -> bool:
		return is_instance_valid(other.node) and other.node != node)
	_entries.append(entry)
	_apply(entry, factor())


func _process(_delta: float) -> void:
	var now := factor()
	if is_equal_approx(now, _applied):
		return
	_applied = now
	for entry in _entries:
		if is_instance_valid(entry.node):
			_apply(entry, now)


func _apply(entry: Entry, size: float) -> void:
	match entry.mode:
		Mode.LABEL:
			entry.node.set(&"pixel_size", entry.pixel_size * size)
			return
		Mode.RESIZE:
			entry.node.scale = entry.scale * size
	var label := entry.node as Label3D
	if label != null:
		# The strategy map has its own.
		label.modulate.a = 1.0 - ZoomScale.map_blend
		label.outline_modulate.a = 1.0 - ZoomScale.map_blend
	entry.node.position = entry.pivot + (entry.position - entry.pivot) * size
