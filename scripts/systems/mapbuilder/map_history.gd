class_name MapHistory
extends RefCounted
## The strokes painted on a map, to go back and forth through.

## The oldest are forgotten past this many.
const MOST := 200

var _done: Array[MapStroke] = []
var _undone: Array[MapStroke] = []


func add(stroke: MapStroke) -> void:
	_done.append(stroke)
	_undone.clear()
	if _done.size() > MOST:
		_done.pop_front()


func can_undo() -> bool:
	return not _done.is_empty()


func can_redo() -> bool:
	return not _undone.is_empty()


func undo() -> void:
	if can_undo():
		var stroke: MapStroke = _done.pop_back()
		stroke.undo()
		_undone.append(stroke)


func redo() -> void:
	if can_redo():
		var stroke: MapStroke = _undone.pop_back()
		stroke.redo()
		_done.append(stroke)
