class_name IslandScreen
extends CanvasLayer
## Shows an IslandRun: its goals during the game, and how it went once the
## island is won or the camp falls, with the game paused behind it. Placeholder
## until there is a proper HUD.

@export var run: IslandRun
@export var save: IslandSave
@export var currency_name: String = "Renown"
@export var met_color := Color(0.6, 0.95, 0.55)
@export var missed_color := Color(1.0, 1.0, 1.0, 0.4)

var _toggle: Button
var _goals: VBoxContainer
var _screen: Control
var _title: Label
var _stats: Label
var _results: VBoxContainer
var _earned: Label
var _continue: Button


func _ready() -> void:
	# The results stand over a paused game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	run.goals_changed.connect(_refresh)
	run.island_won.connect(_show_results)
	run.camp_lost.connect(_show_results)
	_refresh()


func _refresh() -> void:
	visible = run.island != null
	if run.island == null:
		return
	if run.island is EndlessIsland:
		# Only a line to read.
		_toggle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toggle.text = "Capitals %d/%d   Best wave %d" % [run.wave_spawner.capitals_taken(),
				run.wave_spawner.capital_count(), _best_wave()]
		return
	var goals := run.island.goals
	_toggle.text = "Goals %d/%d" % [goals.filter(run.is_met).size(), goals.size()]
	_list_goals(_goals)


func _best_wave() -> int:
	var island := run.island as EndlessIsland
	return EndlessRecords.best_wave(island.biome, island.map_size)


func _list_goals(box: VBoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for goal in run.island.goals:
		var row := Label.new()
		var met := run.is_met(goal)
		var progress := goal.progress(run)
		row.text = "%s %s%s" % ["✓" if met else ("✗" if run.is_missed(goal) else "•"),
				goal.title(run), "" if met or progress.is_empty() else " (%s)" % progress]
		if goal.renown > 0:
			row.text += "   earned before" if run.has_paid_before(goal) else "   +%d" % goal.renown
		row.modulate = met_color if met else (missed_color if run.is_missed(goal) else Color.WHITE)
		box.add_child(row)


func _show_results() -> void:
	if run.island == null:
		return
	_set_results_open(true)
	if not run.won:
		_title.text = "The camp has fallen"
	elif run.over:
		_title.text = "The camp has fallen, but %s is yours" % run.island.display_name
	else:
		_title.text = "%s is yours!" % run.island.display_name
	_stats.text = "Wave %d     Enemies beaten %d     Camp health %d/%d" % [run.wave_spawner.wave,
			run.kills, run.wave_spawner.camp_health, run.full_camp_health]
	_list_goals(_results)
	if run.island is EndlessIsland:
		_earned.text = "Capitals taken %d of %d\n%s" % [run.wave_spawner.capitals_taken(),
				run.wave_spawner.capital_count(),
				"A new record!" if run.is_record else "Your best here is wave %d." % _best_wave()]
	elif run.won and run.island is BuiltIsland:
		_earned.text = "This map can be won."
	elif run.won and run.island.full_renown() == 0:
		_earned.text = "Those are the basics. The other islands are waiting."
	elif run.won:
		_earned.text = "%s +%d   (%d of %d on this island)" % [currency_name, run.renown(),
				Progress.renown_on(run.island), run.island.full_renown()]
		if run.is_first_win() and not run.island.towers.is_empty():
			_earned.text += "\nNew on every island: %s" % " and ".join(
					run.island.towers.map(Campaign.tower_name))
	else:
		_earned.text = "Goals only count once the capital is yours."
	_continue.visible = not run.over
	var open := run.island.goals.filter(func(goal: IslandGoal) -> bool:
		return not run.is_met(goal) and not run.is_missed(goal))
	_continue.text = "Keep playing" if open.is_empty() else "Keep playing (%d goal%s left)" % [
			open.size(), "" if open.size() == 1 else "s"]


func _set_results_open(open: bool) -> void:
	_screen.visible = open
	get_tree().paused = open


func _start_over() -> void:
	_set_results_open(false)
	save.start_over()


func _build_ui() -> void:
	# Bottom right, the list opening upwards.
	var corner := VBoxContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	_goals = VBoxContainer.new()
	_goals.visible = false
	_goals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_child(_goals)
	_toggle = Button.new()
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.toggle_mode = true
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
	_toggle.toggled.connect(func(on: bool) -> void: _goals.visible = on)
	corner.add_child(_toggle)

	# Over everything else, and nothing behind it can be clicked.
	layer = 10
	_screen = ColorRect.new()
	(_screen as ColorRect).color = Color(0.0, 0.0, 0.0, 0.55)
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
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 30)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_stats = Label.new()
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_stats)
	_results = VBoxContainer.new()
	column.add_child(_results)
	_earned = Label.new()
	_earned.add_theme_font_size_override("font_size", 20)
	_earned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_earned)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_continue = Button.new()
	_continue.pressed.connect(_set_results_open.bind(false))
	buttons.add_child(_continue)
	var again := Button.new()
	again.text = "Start over"
	again.pressed.connect(_start_over)
	buttons.add_child(again)
	var leave := Button.new()
	leave.text = "Back to the builder" if run.island is BuiltIsland else "To the sea map"
	leave.pressed.connect(save.leave)
	buttons.add_child(leave)
