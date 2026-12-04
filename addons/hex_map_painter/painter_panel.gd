@tool
extends VBoxContainer
## The painter's side panel in the 3D editor: paint mode, brush settings and
## the button that turns the painted hexes into the real terrain.

signal paint_mode_toggled(on: bool)
signal build_requested

enum Mode { SET, RAISE, LOWER }

const MAX_BRUSH_SIZE := 12

var level: int:
	get:
		return int(_level.value)
	set(value):
		_level.value = value
## 1 paints a single hex, 2 adds its neighbours, and so on.
var brush_size: int:
	get:
		return int(_size.value)
	set(value):
		_size.value = clampi(value, 1, MAX_BRUSH_SIZE)
var mode: Mode:
	get:
		return _mode.selected as Mode

var _paint: Button
var _level: SpinBox
var _size: SpinBox
var _mode: OptionButton
var _status: Label


func _init() -> void:
	name = "HexMapPainter"
	custom_minimum_size.x = 190

	var title := Label.new()
	title.text = "Hex Map Painter"
	title.add_theme_font_size_override(&"font_size", 15)
	add_child(title)

	_paint = Button.new()
	_paint.text = "Paint"
	_paint.toggle_mode = true
	_paint.tooltip_text = "Show the map as plain hex columns and paint them."
	_paint.toggled.connect(func(on: bool) -> void: paint_mode_toggled.emit(on))
	add_child(_paint)

	_mode = OptionButton.new()
	_mode.add_item("Set level", Mode.SET)
	_mode.add_item("Raise by 1", Mode.RAISE)
	_mode.add_item("Lower by 1", Mode.LOWER)
	_mode.tooltip_text = "Raise and lower change each hex once per stroke."
	add_child(_mode)

	_level = _spin_row("Level", 0, 1, "0 is water. Ctrl+click a hex to pick its level.")
	_size = _spin_row("Brush size", 1, MAX_BRUSH_SIZE, "[ and ] change it while painting.")
	_size.value = 2

	var help := Label.new()
	help.text = "Left drag: paint\nCtrl+click: pick level\n[ ]: brush size\nCtrl+Z: undo a stroke"
	help.modulate = Color(1, 1, 1, 0.6)
	add_child(help)

	var build := Button.new()
	build.text = "Build terrain"
	build.tooltip_text = "Leave paint mode and generate the real terrain from the hexes."
	build.pressed.connect(func() -> void: build_requested.emit())
	add_child(build)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1.0, 0.75, 0.4)
	add_child(_status)


## Fits the controls to the map being edited (null when none).
func set_map(map: MapGenerator) -> void:
	if map != null:
		_level.max_value = map.level_count
		if _level.value == 0:
			_level.value = 1
	_status.text = ""


## Shows the paint button pressed or not, without emitting the signal.
func set_painting(on: bool) -> void:
	_paint.set_pressed_no_signal(on)


func show_status(text: String) -> void:
	_status.text = text


func _spin_row(text: String, low: int, high: int, tooltip: String) -> SpinBox:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.rounded = true
	spin.tooltip_text = tooltip
	row.add_child(spin)
	add_child(row)
	return spin
