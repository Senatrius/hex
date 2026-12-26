class_name SeaMap
extends Control
## The sea with the campaign's islands: which are open, what is done on each,
## and sailing to one. The game starts here. Placeholder until there is a
## proper one.

@export var campaign: Campaign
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
var _goals: VBoxContainer
var _sail: Button


func _ready() -> void:
	_build_ui()
	var start := IslandScene.last_played
	if not campaign.islands.has(start):
		start = campaign.islands[0]
	choose(start)


## Shows `island` in the panel.
func choose(island: Island) -> void:
	_chosen = island
	for shown in _islands:
		shown.is_chosen = shown.island == island
	var is_open := Campaign.is_open(island)
	var wave := IslandSave.saved_wave(island)
	_title.text = island.display_name
	_state.text = _state_of(island)
	_sail.text = "Continue" if wave >= 0 else "Set sail"
	_sail.disabled = not is_open
	for row in _goals.get_children():
		row.queue_free()
	var paid := Progress.goals_met(island)
	for goal in island.goals:
		var row := Label.new()
		var met := paid.has(goal.id)
		row.text = "%s %s   %s" % ["✓" if met else "•", goal.summary(), "earned" if met else "+%d" % goal.renown]
		row.modulate = met_color if met else Color.WHITE
		_goals.add_child(row)


## How the player stands on `island`.
func _state_of(island: Island) -> String:
	if not Campaign.is_open(island):
		return "Opens at %d %s" % [island.renown_needed, currency_name.to_lower()]
	var text := "%s %d/%d" % [currency_name, Progress.renown_on(island), island.full_renown()]
	var wave := IslandSave.saved_wave(island)
	if wave >= 0:
		text += "\nGame in progress, wave %d" % wave
	return text


func _sail_there() -> void:
	if Campaign.is_open(_chosen):
		IslandScene.play(get_tree(), _chosen)


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sea := ColorRect.new()
	sea.color = sea_color
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sea)

	# Left of the panel, each island where it says it lies.
	var waters := Control.new()
	waters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	waters.offset_right = -(PANEL_WIDTH + 72.0)
	waters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(waters)
	for island in campaign.islands:
		# Never enters the tree, so it builds nothing.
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
		shown.set_state(_state_of(island))
		shown.pressed.connect(choose.bind(island))
		_islands.append(shown)
		generator.free()

	var total := Label.new()
	total.text = "%s %d/%d" % [currency_name, Progress.total_renown(), campaign.full_renown()]
	total.add_theme_font_size_override("font_size", 24)
	total.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	add_child(total)
	var quit := Button.new()
	quit.text = "Quit"
	quit.focus_mode = Control.FOCUS_NONE
	quit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	quit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	quit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	quit.pressed.connect(func() -> void: get_tree().quit())
	add_child(quit)
	_build_panel()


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
	var margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 20)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = PANEL_WIDTH
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)
	_state = Label.new()
	column.add_child(_state)
	_goals = VBoxContainer.new()
	column.add_child(_goals)
	_sail = Button.new()
	_sail.focus_mode = Control.FOCUS_NONE
	_sail.pressed.connect(_sail_there)
	column.add_child(_sail)
