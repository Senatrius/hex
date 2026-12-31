class_name ZoomScaler
extends Node

enum Mode {
	RESIZE,
	MOVE,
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
		label.modulate.a = 1.0 - ZoomScale.map_blend
		label.outline_modulate.a = 1.0 - ZoomScale.map_blend
	entry.node.position = entry.pivot + (entry.position - entry.pivot) * size
