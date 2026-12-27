class_name TowerPanel
extends CanvasLayer
## Everything about the selected tower, on the right: what it is, its numbers,
## what it has done, and what can be done with it (level up, whom to shoot
## first, sell). Placeholder until there is a proper HUD.
##
## Scene setup: a node with this script in the main scene.

@export var tower_builder: TowerBuilder

const WIDTH := 280.0
const TOP := 44
const MARGIN := 16
## With its padding.
const OUTER_WIDTH := WIDTH + 20.0
## Most upgrades a milestone can offer.
const MOST_CHOICES := 4
## How often what it has done is brought up to date.
const LIVE_SECONDS := 0.25

var _panel: PanelContainer
var _title: Label
var _level: Label
var _stats: GridContainer
var _stats_shown: Array = []
var _live: GridContainer
var _average: Label
var _wave_name: Label
var _wave_damage: Label
var _total_damage: Label
var _kills: Label
var _upgrades: Label
var _notes: Label
var _level_button: Button
var _choice_buttons: Array[Button] = []
var _order_row: HBoxContainer
var _order_choice: OptionButton
var _order_all_button: Button
var _sell_button: Button
var _live_in := 0.0


func _ready() -> void:
	_build_ui()
	tower_builder.refreshed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	_live_in -= GameSpeed.real_seconds(delta)
	if _panel.visible and _live_in <= 0.0:
		_live_in = LIVE_SECONDS
		_refresh_live(_tower())


## The tower shown, or null.
func _tower() -> Tower:
	return null if tower_builder.is_placing() else tower_builder.selected_tower()


func _refresh() -> void:
	var tower := _tower()
	_panel.visible = tower != null
	if tower == null:
		return
	_title.text = tower.display_name
	_level.text = "Level %d" % tower.level
	if tower.levels != null:
		_level.text += "/%d" % tower.levels.max_level
	_show_stats(tower.stat_rows())
	_refresh_live(tower)
	_upgrades.visible = not tower.perks.is_empty()
	_upgrades.text = "Upgrades: " + ", ".join(tower.perks.map(
			func(perk: TowerPerk) -> String: return perk.display_name))
	_notes.text = tower_builder.notes_on(tower)
	_notes.visible = not _notes.text.is_empty()
	_refresh_level_buttons(tower)
	_order_row.visible = tower.chooses_targets()
	_order_choice.select(tower.target_order)
	_order_all_button.tooltip_text = "The same for every %s" % tower.display_name.to_lower()
	_sell_button.text = "Sell (+%d gold)" % tower_builder.refund_for(tower)
	if tower.formation != null:
		_sell_button.text += ", breaks %s" % tower.formation.recipe.display_name


func _show_stats(rows: Array[PackedStringArray]) -> void:
	if rows == _stats_shown:
		return
	_stats_shown = rows
	for label in _stats.get_children():
		_stats.remove_child(label)
		label.queue_free()
	for row in rows:
		_add_row(_stats, row[0]).text = row[1]


func _refresh_live(tower: Tower) -> void:
	if tower == null:
		return
	var tally := tower.tally
	# Towers that only help have nothing to show here.
	_live.visible = tower.damage > 0.0 or tally.total_damage > 0.0
	_average.text = EnemyReadout.short(tally.average_dps())
	_wave_name.text = "Damage this wave" if tower_builder.is_wave_running() else "Damage last wave"
	_wave_damage.text = EnemyReadout.short(tally.wave_damage)
	_total_damage.text = EnemyReadout.short(tally.total_damage)
	_kills.text = str(tally.kills)


func _refresh_level_buttons(tower: Tower) -> void:
	var choices: Array[TowerPerk] = []
	var can_level := not tower.dormant and tower.can_level_up()
	if can_level:
		choices = tower.next_choices()
	# Never hidden and shown again: a button under the mouse would blink and
	# drop its press on every level.
	_level_button.visible = can_level and choices.is_empty()
	for index in _choice_buttons.size():
		_choice_buttons[index].visible = index < choices.size()
	if not can_level:
		return
	var price := tower.level_up_cost()
	var affordable := tower_builder.treasury.can_afford(price)
	_level_button.disabled = not affordable
	_level_button.text = "Level %d (%d gold) [%s]" % [tower.level + 1, price,
			TowerBuilder.action_key_name(TowerBuilder.LEVEL_UP_ACTION)]
	for index in mini(choices.size(), _choice_buttons.size()):
		var button := _choice_buttons[index]
		button.disabled = not affordable
		button.text = "%s (%d gold)\n%s" % [choices[index].display_name, price, choices[index].description]


## Takes the selected tower up a level, by choice `index` at a milestone.
func _level_up(index := -1) -> void:
	var tower := _tower()
	if tower == null:
		return
	var choices := tower.next_choices()
	if index < 0:
		tower_builder.level_up(tower.cell)
	elif index < choices.size():
		tower_builder.level_up(tower.cell, choices[index])


func _build_ui() -> void:
	# A container over the whole screen keeps the panel at its smallest size,
	# at the top of the right side.
	var screen := MarginContainer.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_theme_constant_override("margin_right", MARGIN)
	# Below the gold, which is what levels are paid with.
	screen.add_theme_constant_override("margin_top", TOP)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.22, 0.25, 0.30, 0.94)
	back.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", back)
	screen.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_theme_constant_override("separation", 5)
	margin.add_child(box)

	var top := HBoxContainer.new()
	box.add_child(top)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_level = Label.new()
	top.add_child(_level)

	_stats = _add_grid(box)
	box.add_child(HSeparator.new())
	_live = _add_grid(box)
	_average = _add_row(_live, "Average DPS")
	_average.tooltip_text = "While it has something to shoot at"
	_average.mouse_filter = Control.MOUSE_FILTER_PASS
	_wave_damage = _add_row(_live, "Damage this wave")
	_wave_name = _live.get_child(_wave_damage.get_index() - 1)
	_total_damage = _add_row(_live, "Total damage")
	_kills = _add_row(_live, "Kills")
	_upgrades = _add_text(box, Color(1.0, 0.9, 0.55))
	_notes = _add_text(box, Color(1.0, 0.8, 0.6))

	_level_button = _add_button(box, _level_up)
	for index in MOST_CHOICES:
		var choice := _add_button(box, _level_up.bind(index))
		choice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choice.custom_minimum_size.x = WIDTH
		choice.alignment = HORIZONTAL_ALIGNMENT_LEFT
		choice.add_theme_font_size_override("font_size", 13)
		_choice_buttons.append(choice)
	_order_row = HBoxContainer.new()
	box.add_child(_order_row)
	var order_label := Label.new()
	order_label.text = "Target [%s]" % TowerBuilder.action_key_name(TowerBuilder.TARGET_ACTION)
	order_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_order_row.add_child(order_label)
	_order_choice = OptionButton.new()
	_order_choice.focus_mode = Control.FOCUS_NONE
	for rule: TargetOrder.Rule in TargetOrder.Rule.values():
		_order_choice.add_item(TargetOrder.name_of(rule), rule)
	_order_choice.item_selected.connect(func(index: int) -> void:
		if _tower() != null:
			tower_builder.set_target_order(_tower().cell, index as TargetOrder.Rule))
	_order_row.add_child(_order_choice)
	_order_all_button = _add_button(_order_row, func() -> void:
		if _tower() != null:
			tower_builder.share_target_order(_tower().cell))
	_order_all_button.text = "For all"
	_sell_button = _add_button(box, func() -> void:
		if _tower() != null:
			tower_builder.sell(_tower().cell))


func _add_grid(box: Container) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 0)
	box.add_child(grid)
	return grid


## A line with a name on the left; returns the label on its right.
func _add_row(grid: GridContainer, text: String) -> Label:
	var name_label := Label.new()
	name_label.text = text
	name_label.modulate.a = 0.7
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(name_label)
	var value := Label.new()
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(value)
	return value


func _add_text(box: Container, tint: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH
	label.add_theme_font_size_override("font_size", 14)
	label.modulate = tint
	box.add_child(label)
	return label


func _add_button(box: Container, pressed: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	box.add_child(button)
	return button
