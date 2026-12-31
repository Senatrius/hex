class_name Ui
extends RefCounted


static func label(parent: Node, text := "", font_size := 0) -> Label:
	var made := Label.new()
	made.text = text
	if font_size > 0:
		made.add_theme_font_size_override("font_size", font_size)
	parent.add_child(made)
	return made


static func paragraph(parent: Node, text := "", width := 0.0, font_size := 0) -> Label:
	var made := label(parent, text, font_size)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.custom_minimum_size.x = width
	return made


static func button(parent: Node, text: String, pressed: Callable) -> Button:
	var made := Button.new()
	made.text = text
	made.focus_mode = Control.FOCUS_NONE
	made.pressed.connect(pressed)
	parent.add_child(made)
	return made


static func switch(parent: Node, text: String, is_on: bool, toggled: Callable) -> CheckButton:
	var made := CheckButton.new()
	made.text = text
	made.focus_mode = Control.FOCUS_NONE
	made.button_pressed = is_on
	made.toggled.connect(toggled)
	parent.add_child(made)
	return made


static func column(parent: Node, separation := 4) -> VBoxContainer:
	var made := VBoxContainer.new()
	made.add_theme_constant_override("separation", separation)
	parent.add_child(made)
	return made


static func row(parent: Node, separation := 4) -> HBoxContainer:
	var made := HBoxContainer.new()
	made.add_theme_constant_override("separation", separation)
	parent.add_child(made)
	return made


static func margin(parent: Node, size: int) -> MarginContainer:
	var made := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		made.add_theme_constant_override("margin_" + side, size)
	parent.add_child(made)
	return made


static func scroll(parent: Node) -> ScrollContainer:
	var made := ScrollContainer.new()
	made.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(made)
	return made


static func stats(parent: Node) -> GridContainer:
	var made := GridContainer.new()
	made.columns = 2
	made.add_theme_constant_override("v_separation", 0)
	parent.add_child(made)
	return made


static func stat(grid: GridContainer, text: String) -> Label:
	var name_label := label(grid, text)
	name_label.modulate.a = 0.7
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := label(grid)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return value


static func window(layer: CanvasLayer, shade: float, separation: int) -> VBoxContainer:
	var screen := ColorRect.new()
	screen.color = Color(0.0, 0.0, 0.0, shade)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(screen)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	return column(margin(panel, 28), separation)


static func overlay(layer: Node) -> MarginContainer:
	var made := MarginContainer.new()
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(made)
	return made


static func clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
