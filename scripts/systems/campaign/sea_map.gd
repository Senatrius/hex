class_name SeaMap
extends Control

@export var campaign: Campaign
@export var endless: EndlessMode
## Tells what the numbers painted on the maps mean, for the pictures.
@export var map_scene: PackedScene
@export var currency_name: String = "Renown"
@export var sea_color := Color(0.25, 0.47, 0.62)
## How big islands are drawn: pixels from a hex's middle to its corner.
@export_range(0.5, 5.0, 0.1) var picture_scale: float = 1.3
@export var met_color := Color(0.6, 0.95, 0.55)

const PANEL_WIDTH := 300.0

var _islands: Array[SeaIsland] = []
var _chosen: Island
var _title: Label
var _state: Label
var _towers: Label
var _total: Label
var _open_unlocks: Button
var _unlocks: UnlockScreen
var _endless: EndlessScreen
var _goals: VBoxContainer
var _sail: Button
var _difficulties: HBoxContainer
var _difficulty_summary: Label


func _ready() -> void:
	_build_ui()
	var start := IslandScene.last_played
	if not campaign.islands.has(start):
		var ahead := campaign.islands.find_custom(func(island: Island) -> bool:
			return Campaign.is_open(island) and not Progress.has_won(island))
		start = campaign.islands[maxi(ahead, 0)]
	_refresh()
	choose(start)


func choose(island: Island) -> void:
	_chosen = island
	for shown in _islands:
		shown.is_chosen = shown.island == island
	var is_open := Campaign.is_open(island)
	var wave := IslandSave.saved_wave(island)
	_title.text = island.display_name
	_state.text = _state_of(island)
	_towers.text = island.summary if island.towers.is_empty() else _towers_of(island)
	_towers.modulate = met_color if Progress.has_won(island) else Color.WHITE
	_towers.visible = not _towers.text.is_empty()
	_sail.text = "Continue" if wave >= 0 else "Set sail"
	_sail.disabled = not is_open
	_show_difficulties()
	for row in _goals.get_children():
		row.queue_free()
	var paid := Progress.goals_met(island)
	for goal in island.goals:
		var row := Label.new()
		var met := paid.has(goal.id)
		row.text = "%s %s" % ["✓" if met else "•", goal.summary()]
		if goal.renown > 0:
			row.text += "   earned" if met else "   +%d" % goal.renown
		row.modulate = met_color if met else Color.WHITE
		_goals.add_child(row)


func _state_of(island: Island) -> String:
	if not Campaign.is_open(island):
		return "Opens at %d %s" % [island.renown_needed, currency_name.to_lower()]
	var text := "Done" if Progress.has_won(island) else "Optional"
	if island.full_renown() > 0:
		text = "%s %d/%d" % [currency_name, Progress.renown_on(island), island.full_renown()]
	var wave := IslandSave.saved_wave(island)
	if wave >= 0:
		text += "\nGame in progress, wave %d" % wave
	return text


func _show_difficulties() -> void:
	for button in _difficulties.get_children():
		button.queue_free()
	var balance := _chosen.balance if _chosen.balance != null else GameBalance.usual()
	var saved := IslandSave.saved_difficulty(_chosen)
	var current := balance.difficulty(saved if not saved.is_empty() else Settings.difficulty())
	for difficulty in balance.difficulties:
		var button := Ui.button(_difficulties, difficulty.display_name, _on_difficulty_chosen.bind(difficulty))
		button.toggle_mode = true
		button.button_pressed = difficulty == current
		button.disabled = not saved.is_empty()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_difficulty_summary.text = current.summary


func _on_difficulty_chosen(difficulty: Difficulty) -> void:
	Settings.set_difficulty(difficulty.id)
	_show_difficulties()


func _towers_of(island: Island) -> String:
	var names := " and ".join(island.towers.map(Campaign.tower_name))
	return "%s: yours everywhere" % names if Progress.has_won(island) \
			else "Brings %s. Win here to keep %s." % [names, "it" if island.towers.size() == 1 else "them"]


func _refresh() -> void:
	_total.text = "%s %d/%d" % [currency_name, Progress.total_renown(), campaign.full_renown()]
	_open_unlocks.text = "Unlocks (%d to spend)" % Progress.renown_left()
	for shown in _islands:
		shown.set_state(_state_of(shown.island))


func _on_try_everything(on: bool) -> void:
	Settings.set_tries_everything(on)
	_refresh()
	choose(_chosen)


func _sail_there() -> void:
	if Campaign.is_open(_chosen):
		IslandScene.play(get_tree(), _chosen)


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sea := ColorRect.new()
	sea.color = sea_color
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sea)

	var waters := Control.new()
	waters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	waters.offset_right = -(PANEL_WIDTH + 72.0)
	waters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(waters)
	for island in campaign.islands:
		var generator := map_scene.instantiate() as MapGenerator
		island.set_up(generator)
		var shown := SeaIsland.new(island, IslandPicture.build(island.map_data, generator), picture_scale)
		waters.add_child(shown)
		shown.set_anchor(SIDE_LEFT, island.sea_position.x)
		shown.set_anchor(SIDE_RIGHT, island.sea_position.x)
		shown.set_anchor(SIDE_TOP, island.sea_position.y)
		shown.set_anchor(SIDE_BOTTOM, island.sea_position.y)
		var half := shown.size * 0.5
		shown.offset_left = -half.x
		shown.offset_right = half.x
		shown.offset_top = -half.y
		shown.offset_bottom = half.y
		shown.pressed.connect(choose.bind(island))
		_islands.append(shown)
		generator.free()

	var corner := HBoxContainer.new()
	corner.add_theme_constant_override("separation", 20)
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	add_child(corner)
	_total = Ui.label(corner, "", 24)
	_open_unlocks = Button.new()
	_open_unlocks.focus_mode = Control.FOCUS_NONE
	corner.add_child(_open_unlocks)
	var endless_button := Button.new()
	endless_button.text = "Endless"
	endless_button.focus_mode = Control.FOCUS_NONE
	corner.add_child(endless_button)
	var quit := Button.new()
	quit.text = "Quit"
	quit.focus_mode = Control.FOCUS_NONE
	quit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	quit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	quit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	quit.pressed.connect(func() -> void: get_tree().quit())
	add_child(quit)
	_build_panel()
	if OS.is_debug_build():
		var debug := HBoxContainer.new()
		debug.add_theme_constant_override("separation", 12)
		debug.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
		debug.grow_vertical = Control.GROW_DIRECTION_BEGIN
		add_child(debug)
		Ui.button(debug, "Run logs (debug)", RunLog.open_folder)
		Ui.button(debug, "Map builder", func() -> void: MapBuilder.enter(get_tree()))
		var everything := CheckButton.new()
		everything.text = "Try everything (debug)"
		everything.focus_mode = Control.FOCUS_NONE
		everything.button_pressed = Settings.tries_everything()
		everything.toggled.connect(_on_try_everything)
		debug.add_child(everything)
	_unlocks = UnlockScreen.new(campaign, currency_name)
	add_child(_unlocks)
	_unlocks.changed.connect(_refresh)
	_open_unlocks.pressed.connect(_unlocks.open)
	_endless = EndlessScreen.new(endless, map_scene)
	add_child(_endless)
	endless_button.pressed.connect(_endless.open)
	if IslandScene.last_played is EndlessIsland:
		_endless.open()


func _build_panel() -> void:
	var side := MarginContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.add_theme_constant_override("margin_right", 20)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(side)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_child(panel)
	var margin := Ui.margin(panel, 20)
	var column := Ui.column(margin, 12)
	column.custom_minimum_size.x = PANEL_WIDTH
	_title = Ui.paragraph(column, "", 0.0, 24)
	_state = Ui.label(column)
	_towers = Ui.paragraph(column)
	_goals = Ui.column(column)
	_difficulties = Ui.row(column)
	_difficulty_summary = Ui.paragraph(column)
	_difficulty_summary.modulate = Color(1.0, 1.0, 1.0, 0.75)
	_sail = Ui.button(column, "", _sail_there)
