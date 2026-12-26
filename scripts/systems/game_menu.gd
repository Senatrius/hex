class_name GameMenu
extends CanvasLayer
## The menu behind Esc, with the game paused: go on, save and leave for the sea
## map, or start over. Placeholder until there is a proper one.
##
## Scene setup: the first node in the main scene. Input reaches later nodes
## first, so Esc cancels a held card or a tower being placed before it opens
## this.

@export var save: IslandSave
@export var currency_name: String = "Renown"

var _screen: ColorRect
var _title: Label
var _note: Label
var _start_over: Button
## Start over was pressed once and asks to be sure.
var _is_sure := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	# Paused by something else (the results).
	if get_tree().paused and not _screen.visible:
		return
	set_open(not _screen.visible)
	get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	_screen.visible = open
	get_tree().paused = open
	_is_sure = false
	_refresh()


func _refresh() -> void:
	_title.text = save.run.island.display_name
	_note.text = "%s %d" % [currency_name, Progress.total_renown()]
	if save.wave_spawner.running:
		_note.text += "\nIf you leave now, you come back to just before this wave."
	_start_over.text = "Sure? This game will be lost" if _is_sure else "Start over"


func _on_leave() -> void:
	var error := save.leave()
	if error != OK:
		_note.text = "The game couldn't be saved: %s" % error_string(error)


func _on_start_over() -> void:
	if not _is_sure:
		_is_sure = true
		_refresh()
		return
	save.start_over()


func _build_ui() -> void:
	# Over everything, the results too.
	layer = 20
	_screen = ColorRect.new()
	_screen.color = Color(0.0, 0.0, 0.0, 0.8)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.visible = false
	add_child(_screen)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size.x = 280.0
	margin.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_note = Label.new()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_note)
	column.add_child(_make_button("Continue", set_open.bind(false)))
	column.add_child(_make_button("Save and leave", _on_leave))
	_start_over = _make_button("Start over", _on_start_over)
	column.add_child(_start_over)
	column.add_child(_make_switch("Health bars", Settings.health_bars(), Settings.set_health_bars))
	column.add_child(_make_switch("Damage numbers", Settings.damage_numbers(), Settings.set_damage_numbers))
	column.add_child(_make_switch("Lightning flashes", Settings.flashes(), Settings.set_flashes))


func _make_switch(text: String, on: bool, toggled: Callable) -> CheckButton:
	var switch := CheckButton.new()
	switch.text = text
	switch.focus_mode = Control.FOCUS_NONE
	switch.button_pressed = on
	switch.toggled.connect(toggled)
	return switch


func _make_button(text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	return button
