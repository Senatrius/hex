class_name UnlockScreen
extends ColorRect

signal changed

var campaign: Campaign
var currency_name := "Renown"
var owned_color := Color(0.6, 0.95, 0.55)

const COLUMN_WIDTH := 260.0

var _left: Label
var _columns: HBoxContainer


func _init(p_campaign: Campaign, p_currency_name: String) -> void:
	campaign = p_campaign
	currency_name = p_currency_name


func _ready() -> void:
	color = Color(0.04, 0.07, 0.10, 0.95)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	hide()


func open() -> void:
	_refresh()
	show()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	hide()
	changed.emit()


func _on_bought(unlock: Unlock) -> void:
	if Progress.buy(unlock):
		_refresh()
		changed.emit()


func _refresh() -> void:
	_left.text = "%d %s to spend" % [Progress.renown_left(), currency_name.to_lower()]
	Ui.clear(_columns)
	var boxes: Dictionary[String, VBoxContainer] = {}
	for unlock in campaign.unlocks:
		if not boxes.has(unlock.group()):
			boxes[unlock.group()] = _add_column(unlock.group())
		boxes[unlock.group()].add_child(_make_row(unlock))


func _make_row(unlock: Unlock) -> Control:
	var row := VBoxContainer.new()
	var top := Ui.row(row)
	var title := Ui.label(top, unlock.title())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Progress.has_bought(unlock):
		title.modulate = owned_color
		var owned := Ui.label(top, "Unlocked")
		owned.modulate = owned_color
	else:
		var buy := Button.new()
		buy.text = "%d %s" % [unlock.cost, currency_name.to_lower()]
		buy.focus_mode = Control.FOCUS_NONE
		var missing := campaign.towers_missing_for(unlock)
		buy.disabled = not missing.is_empty() or Progress.renown_left() < unlock.cost
		buy.pressed.connect(_on_bought.bind(unlock))
		top.add_child(buy)
		if not missing.is_empty():
			_add_text(row, "Needs %s" % " and ".join(missing.map(_where_from)), Color(1.0, 0.82, 0.5))
	_add_text(row, unlock.description(), Color(1.0, 1.0, 1.0, 0.7))
	return row


func _where_from(tower: PackedScene) -> String:
	var island := campaign.island_with(tower)
	return Campaign.tower_name(tower) + (" (win %s)" % island.display_name if island != null else "")


func _add_text(row: Control, text: String, tint: Color) -> void:
	var label := Ui.paragraph(row, text, COLUMN_WIDTH, 13)
	label.modulate = tint


func _add_column(heading: String) -> VBoxContainer:
	var scroll := Ui.scroll(_columns)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.x = COLUMN_WIDTH + 16.0
	var column := Ui.column(scroll, 14)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.label(column, heading, 20)
	return column


func _build_ui() -> void:
	var margin := Ui.margin(self, 40)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := Ui.column(margin, 20)
	var top := Ui.row(page)
	_left = Ui.label(top, "", 28)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.button(top, "Back to the sea", _close)
	_columns = Ui.row(page, 32)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
