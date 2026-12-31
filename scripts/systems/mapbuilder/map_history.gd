class_name MapHistory
extends RefCounted

const MOST := 200

var _done: Array[MapEdit] = []
var _undone: Array[MapEdit] = []


func add(edit: MapEdit) -> void:
	_done.append(edit)
	_undone.clear()
	if _done.size() > MOST:
		_done.pop_front()


func did_last(edit: MapEdit) -> bool:
	return can_undo() and _done[-1] == edit


func can_undo() -> bool:
	return not _done.is_empty()


func can_redo() -> bool:
	return not _undone.is_empty()


func undo() -> MapEdit:
	if not can_undo():
		return null
	var edit: MapEdit = _done.pop_back()
	edit.undo()
	_undone.append(edit)
	return edit


func redo() -> MapEdit:
	if not can_redo():
		return null
	var edit: MapEdit = _undone.pop_back()
	edit.redo()
	_done.append(edit)
	return edit
