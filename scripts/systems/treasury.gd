class_name Treasury
extends Node
## The player's gold. The UI is a placeholder until there is a proper HUD.

signal gold_changed(gold: int)

@export var starting_gold: int = 20

var gold: int

var _label: Label


func _ready() -> void:
	gold = starting_gold
	var layer := CanvasLayer.new()
	layer.name = "TreasuryUI"
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_label)
	_update_label()


func can_afford(amount: int) -> bool:
	return gold >= amount


## Takes `amount` gold if there is enough. Returns whether it did.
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
