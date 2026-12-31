class_name Treasury
extends Node

signal gold_changed(gold: int)


var gold: int

var _label: Label


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TreasuryUI"
	add_child(layer)
	_label = Ui.label(layer)
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_update_label()


func can_afford(amount: int) -> bool:
	return gold >= amount


func spend(amount: int) -> bool:
	if not can_afford(amount):
		return false
	gold -= amount
	_changed()
	return true


func earn(amount: int) -> void:
	gold += amount
	_changed()


func _changed() -> void:
	_update_label()
	gold_changed.emit(gold)


func _update_label() -> void:
	_label.text = "Gold %d" % gold


func save_state() -> Dictionary:
	return {"gold": gold}


func load_state(state: Dictionary) -> void:
	gold = state["gold"]
	_changed()
