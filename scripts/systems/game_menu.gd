class_name GameMenu
extends CanvasLayer

@export var save: IslandSave
@export var currency_name: String = "Renown"

var _title: Label
var _note: Label
var _start_over: Button
var _is_sure := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"ui_cancel"):
		return
	if get_tree().paused and not visible:
		return
	set_open(not visible)
	get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	visible = open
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
	layer = 20
	visible = false
	var column := Ui.window(self, 0.8, 12)
	column.custom_minimum_size.x = 280.0
	_title = Ui.label(column, "", 30)
	_note = Ui.label(column)
	for label: Label in [_title, _note]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Ui.button(column, "Continue", set_open.bind(false))
	Ui.button(column, "Save and leave", _on_leave)
	_start_over = Ui.button(column, "Start over", _on_start_over)
	Ui.switch(column, "Health bars", Settings.health_bars(), Settings.set_health_bars)
	Ui.switch(column, "Damage numbers", Settings.damage_numbers(), Settings.set_damage_numbers)
	Ui.switch(column, "Lightning flashes", Settings.flashes(), Settings.set_flashes)
