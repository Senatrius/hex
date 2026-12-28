@tool
@abstract
class_name MapEdit
extends RefCounted
## Something done to a map that MapHistory can take back and do again.


@abstract func undo() -> void


@abstract func redo() -> void
