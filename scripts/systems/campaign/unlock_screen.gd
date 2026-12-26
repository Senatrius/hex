class_name UnlockScreen
extends ColorRect
## Where renown is spent, over the sea map: everything a Campaign has to
## unlock, by kind, with what it does and what it costs. Placeholder until there
## is a proper one.

## Something was bought, or the screen was closed.
signal changed

var campaign: Campaign
var currency_name := "Renown"
var owned_color := Color(0.6, 0.95, 0.55)

## The least a column may shrink to.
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
	for column in _columns.get_children():
		_columns.remove_child(column)
		column.queue_free()
	var boxes: Dictionary[String, VBoxContainer] = {}
	for unlock in campaign.unlocks:
		if not boxes.has(unlock.group()):
			boxes[unlock.group()] = _add_column(unlock.group())
		boxes[unlock.group()].add_child(_make_row(unlock))


func _make_row(unlock: Unlock) -> Control:
	var row := VBoxContainer.new()
	var top := HBoxContainer.new()
	row.add_child(top)
	var title := Label.new()
	title.text = unlock.title()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	if Progress.has_bought(unlock):
		title.modulate = owned_color
		var owned := Label.new()
		owned.text = "Unlocked"
		owned.modulate = owned_color
		top.add_child(owned)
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


## "Sniper (win The island)".
func _where_from(tower: PackedScene) -> String:
	var island := campaign.island_with(tower)
	return Campaign.tower_name(tower) + (" (win %s)" % island.display_name if island != null else "")


func _add_text(row: Control, text: String, tint: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = COLUMN_WIDTH
	label.add_theme_font_size_override("font_size", 13)
	label.modulate = tint
	row.add_child(label)


func _add_column(heading: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.x = COLUMN_WIDTH + 16.0
	_columns.add_child(scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var title := Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 20)
	column.add_child(title)
	return column


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 40)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 20)
	margin.add_child(page)
	var top := HBoxContainer.new()
	page.add_child(top)
	_left = Label.new()
	_left.add_theme_font_size_override("font_size", 28)
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_left)
	var close := Button.new()
	close.text = "Back to the sea"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_close)
	top.add_child(close)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 32)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_columns)
