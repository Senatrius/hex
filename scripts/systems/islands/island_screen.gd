class_name IslandScreen
extends CanvasLayer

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
	Ui.clear(box)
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
	var corner := VBoxContainer.new()
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	_goals = Ui.column(corner)
	_goals.visible = false
	_goals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toggle = Button.new()
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.toggle_mode = true
	_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
	_toggle.toggled.connect(func(on: bool) -> void: _goals.visible = on)
	corner.add_child(_toggle)

	layer = 10
	var column := Ui.window(self, 0.55, 14)
	_screen = get_child(-1)
	_screen.visible = false
	_title = Ui.label(column, "", 30)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats = Ui.label(column)
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results = Ui.column(column)
	_earned = Ui.label(column, "", 20)
	_earned.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var buttons := Ui.row(column, 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_continue = Ui.button(buttons, "", _set_results_open.bind(false))
	Ui.button(buttons, "Start over", _start_over)
	Ui.button(buttons, "Back to the builder" if run.island is BuiltIsland else "To the sea map", save.leave)
