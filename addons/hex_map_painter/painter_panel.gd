@tool
extends VBoxContainer
## The painter's side panel in the 3D editor: paint mode, brush settings and
## the button that turns the painted hexes into the real terrain.

signal paint_mode_toggled(on: bool)
signal build_requested
signal live_toggled(on: bool)

enum Mode { SET, RAISE, LOWER, FLATTEN, SMOOTH, MOUNTAIN, VALLEY, ERODE, FEATURE, REGION }

## What each tool does, shown under the tool list.
const MODE_HELP := {
	Mode.SET: "Sets every hex under the brush to Level.",
	Mode.RAISE: "Raises every hex under the brush by 1, once per stroke.",
	Mode.LOWER: "Lowers every hex under the brush by 1, once per stroke.",
	Mode.FLATTEN: "Sets hexes to the level of the hex the stroke started on.",
	Mode.SMOOTH: "Evens out each hex towards its neighbours. Drag over an area to soften it.",
	Mode.MOUNTAIN: "Raises the brush to Level with slopes all around it, never lowering anything. Drag for a ridge.",
	Mode.VALLEY: "Lowers the brush to Level with slopes all around it, never raising anything. Drag for a valley or river bed.",
	Mode.ERODE: "Wears cliffs down: each cliff top under the brush gives one level to the hex below it. Drag over an area again to keep eroding.",
	Mode.FEATURE: "Paints the chosen feature (settlements, treasure, landmarks...) on hexes, or clears it with None. Leaves levels alone.",
	Mode.REGION: "Paints the chosen feature (forest, desert, tundra...) on hexes, or clears it with None. Leaves levels alone."
}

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
		return _mode.get_selected_id() as Mode
	set(value):
		_mode.select(_mode.get_item_index(value))
		_on_mode_selected(_mode.selected)
## Mountain and Valley: levels the slope drops per hex away from the brush.
var steepness: float:
	get:
		return _steepness.value
## Mountain and Valley: 0 gives perfect cones, 1 very uneven slopes.
var roughness: float:
	get:
		return _roughness.value
## Feature brush: 0 for none, otherwise the map's features[feature - 1].
var feature: int:
	get:
		return _feature.get_selected_id()
## Region brush: 0 for none, otherwise the map's regions[region - 1].
var region: int:
	get:
		return _region.get_selected_id()
## Paint on the real terrain, rebuilt as you go, instead of the column preview.
var live: bool:
	get:
		return _live.button_pressed

var _paint: Button
var _level: SpinBox
var _size: SpinBox
var _mode: OptionButton
var _mode_help: Label
var _steepness: SpinBox
var _roughness: SpinBox
var _status: Label
var _live: CheckBox
var _feature: OptionButton
var _region: OptionButton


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

	_live = CheckBox.new()
	_live.text = "Live terrain"
	_live.button_pressed = true
	_live.tooltip_text = "On: paint on the real terrain, rebuilt around the brush as you go.\nOff: paint on plain hex columns, and build the terrain afterwards."
	_live.toggled.connect(func(on: bool) -> void: live_toggled.emit(on))
	add_child(_live)

	_mode = OptionButton.new()
	_mode.add_item("Set level", Mode.SET)
	_mode.add_item("Raise by 1", Mode.RAISE)
	_mode.add_item("Lower by 1", Mode.LOWER)
	_mode.add_item("Flatten", Mode.FLATTEN)
	_mode.add_item("Smooth", Mode.SMOOTH)
	_mode.add_item("Mountain", Mode.MOUNTAIN)
	_mode.add_item("Valley", Mode.VALLEY)
	_mode.add_item("Erode", Mode.ERODE)
	_mode.add_item("Feature", Mode.FEATURE)
	_mode.add_item("Region", Mode.REGION)
	_mode.item_selected.connect(_on_mode_selected)
	add_child(_mode)

	_mode_help = Label.new()
	_mode_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_help.modulate = Color(1, 1, 1, 0.6)
	add_child(_mode_help)

	_level = _spin_row("Level", 0, 1, "0 is water. Ctrl+click a hex to pick its level.")
	_size = _spin_row("Brush size", 1, MAX_BRUSH_SIZE,
			"1 is a single hex. For Mountain and Valley, the size of the flat top or floor.\n[ and ] change it while painting.")
	_size.value = 2
	_feature = OptionButton.new()
	_feature.tooltip_text = "The feature the Feature brush paints."
	_feature.add_item("None", 0)
	add_child(_feature)
	_region = OptionButton.new()
	_region.tooltip_text = "The region the Region brush paints."
	_region.add_item("None", 0)
	add_child(_region)
	_steepness = _spin_row("Steepness", 0.25, 4, "Levels the slope drops per hex. 1 drops a level each hex.")
	_steepness.step = 0.25
	_steepness.rounded = false
	_steepness.value = 1.0
	_roughness = _spin_row("Roughness", 0, 1, "How uneven slopes are. 0 gives perfect cones.")
	_roughness.step = 0.05
	_roughness.rounded = false
	_roughness.value = 0.5
	_on_mode_selected(0)

	var help := Label.new()
	help.text = "Left drag: paint\nCtrl+click: pick level\n[ ]: brush size\nCtrl+Z: undo a stroke"
	help.modulate = Color(1, 1, 1, 0.6)
	add_child(help)

	var build := Button.new()
	build.text = "Rebuild terrain"
	build.tooltip_text = "Leave paint mode and generate the whole terrain from the hexes again."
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
		var chosen_feature := feature
		var chosen_region := region

		_feature.clear()
		_region.clear()
		_feature.add_item("None", 0)
		_region.add_item("None", 0)

		for i in map.features.size():
			var item := map.features[i]
			_feature.add_item(item.display_name if item != null else "(empty)", i + 1)

		for i in map.regions.size():
			var item := map.regions[i]
			_region.add_item(item.display_name if item != null else "(empty)", i + 1)

		_region.select(maxi(_region.get_item_index(chosen_region), 0))
		_region.select(maxi(_region.get_item_index(chosen_region), 0))
	_status.text = ""


## Shows the paint button pressed or not, without emitting the signal.
func set_painting(on: bool) -> void:
	_paint.set_pressed_no_signal(on)


func show_status(text: String) -> void:
	_status.text = text


func _on_mode_selected(index: int) -> void:
	var selected := _mode.get_item_id(index) as Mode
	_mode_help.text = MODE_HELP[selected]
	var sloped := selected == Mode.MOUNTAIN or selected == Mode.VALLEY
	_level.get_parent().visible = selected == Mode.SET or sloped
	_feature.visible = selected == Mode.FEATURE
	_region.visible = selected == Mode.REGION
	_steepness.get_parent().visible = sloped
	_roughness.get_parent().visible = sloped


func _spin_row(text: String, low: float, high: float, tooltip: String) -> SpinBox:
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
