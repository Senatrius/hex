class_name MapOpenScreen
extends ColorRect
## Where the map builder gets a map from: an empty sea, one made up at random, a
## copy of a campaign island's, or one saved before. Placeholder like the rest
## of the builder's panels.

const COLUMN_WIDTH := 250.0

var _builder: MapBuilder
var _saved: VBoxContainer
var _status: Label
var _width: SpinBox
var _height: SpinBox
## The worker making a random map, or -1.
var _task := -1
var _made: HexMapData
var _made_land: Biome
## The saved map whose Delete was pressed once.
var _doomed := ""


func _init(builder: MapBuilder) -> void:
	_builder = builder


func _ready() -> void:
	color = Color(0.1, 0.2, 0.28, 0.96)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	set_process(false)
	hide()


func _exit_tree() -> void:
	# A worker must be waited for before it is forgotten.
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	set_process(false)
	_start("%s map" % _made_land.display_name, _made_land, _made)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	show()
	_status.text = ""
	_doomed = ""
	_list_saved()


func _start(title: String, land: Biome, data: HexMapData) -> MapDraft:
	var draft := MapDraft.create(title, land.id, data)
	if _builder.open(draft):
		hide()
	return draft


func _start_blank() -> void:
	_start("New map", _builder.land(), MapDraft.blank(int(_width.value), int(_height.value)))


func _start_random(land: Biome, size: MapSize) -> void:
	if _task >= 0:
		return
	_status.text = "Making the map..."
	_made_land = land
	var map_seed := randi()
	_task = WorkerThreadPool.add_task(func() -> void:
		_made = MapMaker.make(land.recipe, size.hexes, size.capitals, map_seed))
	set_process(true)


func _start_copy(island: Island) -> void:
	var draft := _start(island.display_name, _builder.settings.land_of(island), island.map_data.copy())
	# So exporting it changes that island.
	draft.export_name = island.map_data.resource_path.get_file().get_basename()


func _open_saved(title: String) -> void:
	var draft := MapDraft.open(title)
	if draft == null:
		_status.text = "\"%s\" can't be read." % title
	elif title == _builder.draft.title:
		hide()
	elif _builder.open(draft):
		hide()


func _delete(title: String) -> void:
	if _doomed != title:
		_doomed = title
	else:
		_doomed = ""
		MapDraft.erase(title)
	_list_saved()


func _list_saved() -> void:
	for row in _saved.get_children():
		row.queue_free()
	var titles := MapDraft.saved_titles()
	if titles.is_empty():
		_saved.add_child(_text("Nothing saved yet."))
	for title in titles:
		var row := HBoxContainer.new()
		_saved.add_child(row)
		var button := _button(title, _open_saved.bind(title))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		row.add_child(button)
		if title != _builder.draft.title:
			row.add_child(_button("Sure?" if title == _doomed else "Delete", _delete.bind(title)))


func _build_ui() -> void:
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 20)
	centre.add_child(page)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	page.add_child(columns)

	var fresh := _column(columns, "Empty")
	fresh.add_child(_text("Nothing but sea to start on."))
	_width = _number(fresh, "Width in hexes")
	_height = _number(fresh, "Height in hexes")
	fresh.add_child(_button("Start", _start_blank))

	var random := _column(columns, "Random")
	random.add_child(_text("A finished map to change as you like."))
	for land in _builder.settings.lands:
		if land.recipe == null:
			continue
		random.add_child(_text(land.display_name))
		var row := HBoxContainer.new()
		random.add_child(row)
		for size in _builder.settings.sizes:
			var button := _button(size.display_name, _start_random.bind(land, size))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)

	var islands := _column(columns, "From an island")
	islands.add_child(_text("Works on a copy. The island only changes if you export."))
	for island in Campaign.current().islands:
		islands.add_child(_button(island.display_name, _start_copy.bind(island)))

	var saved := _column(columns, "Saved")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(COLUMN_WIDTH, 340.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	saved.add_child(scroll)
	_saved = VBoxContainer.new()
	_saved.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_saved)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(_status)
	var back := _button("Back", hide)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	page.add_child(back)


func _column(columns: Container, title: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = COLUMN_WIDTH
	column.add_theme_constant_override("separation", 6)
	columns.add_child(column)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 20)
	column.add_child(label)
	return column


func _number(column: Container, text: String) -> SpinBox:
	var row := HBoxContainer.new()
	column.add_child(row)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var number := SpinBox.new()
	number.min_value = MapDraft.LEAST_HEXES
	number.max_value = MapDraft.MOST_HEXES
	number.value = 64
	row.add_child(number)
	return number


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(1.0, 1.0, 1.0, 0.75)
	return label
