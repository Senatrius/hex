class_name MapBuilderPanel
extends CanvasLayer
## The map builder's controls: tools on the left, the brush at the bottom, and
## the map's name, land, files and what MapCheck found on the right. Placeholder until there is
## a proper one: everything it does goes through MapBuilder.

const LEFT_WIDTH := 240.0
const RIGHT_WIDTH := 268.0
const BRUSH_WIDTH := 480.0
## Between the panels and the window's edge.
const EDGE := 12
const SERIOUS := Color(1.0, 0.55, 0.45)
const MINOR := Color(1.0, 0.86, 0.5)
const FINE := Color(0.6, 0.95, 0.55)

## The tools that shape the land; the others need a choice of what to paint.
const LAND_MODES: Array[MapBrush.Mode] = [MapBrush.Mode.SET, MapBrush.Mode.RAISE,
		MapBrush.Mode.LOWER, MapBrush.Mode.FLATTEN, MapBrush.Mode.SMOOTH, MapBrush.Mode.ERODE,
		MapBrush.Mode.MOUNTAIN, MapBrush.Mode.VALLEY]

var _builder: MapBuilder
var _open_screen: MapOpenScreen
var _tools := ButtonGroup.new()
var _covers: GridContainer
var _places: GridContainer
var _help: Label
var _level: SpinBox
var _size: SpinBox
var _steepness: SpinBox
var _roughness: SpinBox
var _title: LineEdit
var _land: OptionButton
var _width: SpinBox
var _height: SpinBox
var _resize: Button
## What stays in place when the map gets another size (see MapResize).
var _keep := Vector2i.ZERO
var _cover: ColorRect
var _cover_text: Label
var _undo: Button
var _redo: Button
var _export: Button
var _note: Label
var _problems: VBoxContainer
## Export would replace a map and was pressed once: it asks to be sure.
var _is_sure := false
## The controls are being set to what is so, not by the player.
var _is_refreshing := false
## The brush's size while no landmark is painted: those are one hex each.
var _wide_size := 2


func set_up(builder: MapBuilder) -> void:
	_builder = builder
	_build_left()
	_build_right()
	_build_brush()
	_open_screen = MapOpenScreen.new(builder)
	add_child(_open_screen)
	_build_cover()
	builder.changed.connect(_refresh)
	builder.map_shown.connect(_on_map_shown)
	builder.checked.connect(_show_problems)


## Hides everything behind `text` while something loads.
func cover(text: String) -> void:
	_cover_text.text = text
	_cover.show()


func uncover() -> void:
	_cover.hide()


func say(text: String) -> void:
	_note.text = text


## Stops typing, so the keys move the camera again.
func let_go() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


func _on_map_shown() -> void:
	_fill(_covers, _builder.map.regions, MapBrush.Mode.REGION)
	_fill(_places, _builder.map.features, MapBrush.Mode.FEATURE)
	_level.max_value = _builder.map.level_count
	_width.value = _builder.draft.data.width
	_height.value = _builder.draft.data.height
	_update_resize()
	say("")


func _update_resize() -> void:
	var data := _builder.draft.data
	_resize.disabled = int(_width.value) == data.width and int(_height.value) == data.height


func _on_resize() -> void:
	let_go()
	var lost := _builder.resize(int(_width.value), int(_height.value), _keep)
	# Said once the map is there again, which clears what was said before.
	if lost > 0:
		await _builder.map_shown
		say("%d hexes of land were cut off. Undo brings them back." % lost)


func _refresh() -> void:
	_is_refreshing = true
	var brush := _builder.brush
	_level.value = brush.level
	_size.value = brush.size
	_steepness.value = brush.steepness
	_roughness.value = brush.roughness
	_level.get_parent().visible = MapBrush.uses_level(brush.mode)
	_steepness.get_parent().visible = MapBrush.is_sloped(brush.mode)
	_roughness.get_parent().visible = MapBrush.is_sloped(brush.mode)
	_size.editable = not _paints_landmark()
	_help.text = _help_for(brush)
	if not _title.has_focus():
		_title.text = _builder.draft.title
	_land.select(_builder.settings.lands.find(_builder.land()))
	_undo.disabled = not _builder.history.can_undo()
	_redo.disabled = not _builder.history.can_redo()
	_is_sure = false
	if _export != null:
		_export.text = "Export to the project"
		_export.tooltip_text = _builder.draft.export_path()
	_is_refreshing = false


func _help_for(brush: MapBrush) -> String:
	match brush.mode:
		MapBrush.Mode.REGION:
			if brush.region == 0:
				return "Takes ground cover off. Towns and landmarks stay."
			return "Paints this on land. Levels stay."
		MapBrush.Mode.FEATURE:
			if brush.clears_features():
				return "Takes towns and landmarks off. Ground cover stays."
			if _paints_landmark():
				return "One hex each. The road has to run past it."
			return "Hexes that touch are one town."
	return MapBrush.MODE_HELP[brush.mode]


func _paints_landmark() -> bool:
	var brush := _builder.brush
	return brush.mode == MapBrush.Mode.FEATURE and brush.feature > 0 \
			and _builder.map.features[brush.feature - 1].site == HexFeature.Site.LANDMARK


func _pick_tool(mode: MapBrush.Mode, painted: int = 0) -> void:
	var brush := _builder.brush
	if not _paints_landmark():
		_wide_size = brush.size
	brush.mode = mode
	if mode == MapBrush.Mode.REGION:
		brush.region = painted
	elif mode == MapBrush.Mode.FEATURE:
		brush.feature = painted
	_builder.set_brush_size(1 if _paints_landmark() else _wide_size)


func _on_title_entered() -> void:
	_builder.draft.rename(_title.text)
	_title.text = _builder.draft.title


func _on_save() -> void:
	let_go()
	var error := _builder.save()
	say("Saved." if error == OK else "It couldn't be saved: %s" % error_string(error))


func _on_export() -> void:
	let_go()
	var draft := _builder.draft
	if not _is_sure and ResourceLoader.exists(draft.export_path()):
		_is_sure = true
		_export.text = "Sure? This replaces it"
		say(draft.export_path())
		return
	var error := draft.export()
	_refresh()
	say("Exported to %s" % draft.export_path() if error == OK
			else "It couldn't be exported: %s" % error_string(error))


func _show_problems(problems: Array[MapCheck.Problem]) -> void:
	for row in _problems.get_children():
		row.queue_free()
	if problems.is_empty():
		_problems.add_child(_text("Nothing wrong with it.", FINE))
	for problem in problems:
		var color := SERIOUS if problem.is_serious else MINOR
		if problem.hex == HexGrid.NO_HEX:
			_problems.add_child(_text(problem.text, color))
			continue
		var row := _button(problem.text, _builder.look_at_hex.bind(problem.hex))
		row.tooltip_text = "Show where"
		row.flat = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_theme_color_override("font_color", color)
		_problems.add_child(row)


func _build_left() -> void:
	var column := _side(Control.PRESET_LEFT_WIDE, LEFT_WIDTH)
	_heading(column, "Land")
	var land := _grid(column)
	for mode in LAND_MODES:
		var button := _tool(land, MapBrush.MODE_NAMES[mode], _pick_tool.bind(mode))
		button.button_pressed = mode == _builder.brush.mode
	_heading(column, "Ground cover")
	_covers = _grid(column)
	_heading(column, "Places")
	_places = _grid(column)


func _build_brush() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, EDGE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var margin := _margin(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = BRUSH_WIDTH
	margin.add_child(column)
	_help = _text("", Color(1.0, 1.0, 1.0, 0.8))
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_help)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_size = _number(row, "Size", 1.0, MapBrush.MAX_SIZE, 1.0,
			func(value: float) -> void: _builder.set_brush_size(int(value)))
	_size.tooltip_text = "[ and ] change it too."
	_level = _number(row, "Level", 0.0, 1.0, 1.0,
			func(value: float) -> void: _builder.brush.level = int(value))
	_level.tooltip_text = "0 is water. Ctrl+click a hex to pick its level."
	_steepness = _number(row, "Steep", 0.25, 4.0, 0.25,
			func(value: float) -> void: _builder.brush.steepness = value)
	_steepness.tooltip_text = "Levels the slope drops per hex."
	_roughness = _number(row, "Rough", 0.0, 1.0, 0.05,
			func(value: float) -> void: _builder.brush.roughness = value)
	_roughness.tooltip_text = "How uneven slopes are. 0 gives perfect cones."


func _build_right() -> void:
	var column := _side(Control.PRESET_RIGHT_WIDE, RIGHT_WIDTH)
	_title = LineEdit.new()
	_title.max_length = 40
	_title.text_submitted.connect(func(_text: String) -> void: _title.release_focus())
	_title.focus_entered.connect(_builder.camera.set_process.bind(false))
	_title.focus_exited.connect(func() -> void:
		_builder.camera.set_process(true)
		_on_title_entered())
	column.add_child(_title)
	_land = OptionButton.new()
	_land.focus_mode = Control.FOCUS_NONE
	for land in _builder.settings.lands:
		_land.add_item(land.display_name)
	_land.item_selected.connect(func(index: int) -> void:
		_builder.set_land(_builder.settings.lands[index]))
	column.add_child(_land)
	_build_size(column)
	var steps := HBoxContainer.new()
	column.add_child(steps)
	_undo = _button("Undo", _builder.undo)
	_redo = _button("Redo", _builder.redo)
	for button: Button in [_undo, _redo]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps.add_child(button)
	column.add_child(HSeparator.new())
	var play := _button("Play this map", _builder.try_out)
	play.custom_minimum_size.y = 44.0
	column.add_child(play)
	column.add_child(_button("Save", _on_save))
	if MapDraft.can_export():
		_export = _button("", _on_export)
		column.add_child(_export)
	column.add_child(_button("New or open...", func() -> void: _open_screen.open()))
	column.add_child(_button("Back to the sea", _builder.leave))
	_note = _text("", Color(1.0, 1.0, 1.0, 0.8))
	column.add_child(_note)
	column.add_child(HSeparator.new())
	_heading(column, "Map check")
	_problems = VBoxContainer.new()
	column.add_child(_problems)


## The map's width and height, and which part of it stays where it is.
func _build_size(column: Container) -> void:
	_heading(column, "Size in hexes")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var numbers := VBoxContainer.new()
	numbers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(numbers)
	var on_changed := func(_value: float) -> void: _update_resize()
	_width = _number(numbers, "Width", MapDraft.LEAST_HEXES, MapDraft.MOST_HEXES, 1.0, on_changed)
	_height = _number(numbers, "Height", MapDraft.LEAST_HEXES, MapDraft.MOST_HEXES, 1.0, on_changed)
	for number: SpinBox in [_width, _height]:
		(number.get_parent().get_child(0) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sides := GridContainer.new()
	sides.columns = 3
	sides.add_theme_constant_override("h_separation", 2)
	sides.add_theme_constant_override("v_separation", 2)
	row.add_child(sides)
	var group := ButtonGroup.new()
	for y: int in [-1, 0, 1]:
		for x: int in [-1, 0, 1]:
			var side := _button("", func() -> void: _keep = Vector2i(x, y))
			side.toggle_mode = true
			side.button_group = group
			side.button_pressed = _keep == Vector2i(x, y)
			side.custom_minimum_size = Vector2(22.0, 22.0)
			side.tooltip_text = "What stays in place: the map grows and shrinks on the other sides."
			sides.add_child(side)
	_resize = _button("Resize", _on_resize)
	column.add_child(_resize)


func _build_cover() -> void:
	_cover = ColorRect.new()
	_cover.color = Color(0.1, 0.2, 0.28)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	_cover_text = Label.new()
	_cover_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cover_text.add_theme_font_size_override("font_size", 24)
	_cover.add_child(_cover_text)
	_cover.hide()


## Buttons for painting each of `painted`, and for clearing them.
func _fill(grid: GridContainer, painted: Array[HexFeature], mode: MapBrush.Mode) -> void:
	for button in grid.get_children():
		grid.remove_child(button)
		button.queue_free()
	var brush := _builder.brush
	var current := brush.region if mode == MapBrush.Mode.REGION else brush.feature
	for i in painted.size():
		if painted[i] == null:
			continue
		var button := _tool(grid, painted[i].display_name, _pick_tool.bind(mode, i + 1))
		button.button_pressed = brush.mode == mode and current == i + 1
	var clear := _tool(grid, "Clear cover" if mode == MapBrush.Mode.REGION else "Clear places", _pick_tool.bind(mode, 0))
	clear.button_pressed = brush.mode == mode and current == 0


func _side(preset: Control.LayoutPreset, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, EDGE)
	if preset == Control.PRESET_RIGHT_WIDE:
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(panel)
	var margin := _margin(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = width
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	scroll.add_child(column)
	return column


func _margin(panel: PanelContainer) -> MarginContainer:
	var margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 12)
	panel.add_child(margin)
	return margin


func _grid(column: Container) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	return grid


func _tool(grid: Container, text: String, on_pressed: Callable) -> Button:
	var button := _button(text, on_pressed)
	button.toggle_mode = true
	button.button_group = _tools
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 14)
	button.tooltip_text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(button)
	return button


func _number(column: Container, text: String, low: float, high: float, step: float,
		on_changed: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	column.add_child(row)
	var label := Label.new()
	label.text = text
	row.add_child(label)
	var number := SpinBox.new()
	number.min_value = low
	number.max_value = high
	number.step = step
	number.value_changed.connect(func(value: float) -> void:
		if not _is_refreshing:
			on_changed.call(value))
	# Typed or not: the keys are the camera's again after it.
	number.get_line_edit().text_submitted.connect(func(_text: String) -> void: let_go())
	row.add_child(number)
	return number


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_pressed)
	return button


func _heading(column: Container, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 17)
	column.add_child(label)


func _text(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = color
	return label
