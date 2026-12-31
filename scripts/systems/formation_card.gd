class_name FormationCard
extends PanelContainer

signal pressed(formation: Formation)

const WIDTH := 260.0
const OFFER_EDGE := Color(0.45, 1.0, 0.55)
const FORMED_EDGE := Color(1.0, 0.85, 0.45)

var _formation: Formation
var _back := StyleBoxFlat.new()
var _title := Label.new()
var _description := Label.new()
var _facts := GridContainer.new()
var _facts_shown: Array[PackedStringArray] = []
var _live := GridContainer.new()
var _charge := ProgressBar.new()
var _damage: Label
var _kills: Label
var _button := Button.new()


func _init() -> void:
	_back.bg_color = Color(0.22, 0.25, 0.30, 0.94)
	_back.border_width_left = 4
	_back.set_corner_radius_all(4)
	_back.set_content_margin_all(10)
	add_theme_stylebox_override("panel", _back)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	_title.add_theme_font_size_override("font_size", 20)
	box.add_child(_title)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.x = WIDTH
	_description.add_theme_font_size_override("font_size", 14)
	box.add_child(_description)
	for grid: GridContainer in [_facts, _live]:
		grid.columns = 2
		grid.add_theme_constant_override("v_separation", 0)
		box.add_child(grid)
	_damage = Ui.stat(_live, "Damage done")
	_kills = Ui.stat(_live, "Kills")
	_charge.max_value = 1.0
	_charge.show_percentage = false
	_charge.custom_minimum_size.y = 8.0
	box.add_child(_charge)
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(func() -> void: pressed.emit(_formation))
	box.add_child(_button)


func show_formation(formation: Formation, replaced: Array[Formation]) -> void:
	_formation = formation
	var stands := formation.effect != null
	var recipe := formation.recipe
	_back.border_color = FORMED_EDGE if stands else OFFER_EDGE
	_title.text = recipe.display_name
	_description.text = recipe.effect_text
	_show_facts(_facts_of(formation))
	_live.visible = stands
	_charge.visible = formation.effect is ChargedCombo
	if stands:
		_button.text = "Take apart"
		_button.tooltip_text = "Its towers stay as they are"
	else:
		_button.text = "Form the %s" % recipe.display_name
		_button.tooltip_text = "Free. Its towers keep working and can still be levelled"
		if not replaced.is_empty():
			_button.text += ", replaces %s" % ", ".join(replaced.map(
					func(other: Formation) -> String: return other.recipe.display_name))
	refresh_live()


func refresh_live() -> void:
	if _formation == null or _formation.effect == null:
		return
	_damage.text = EnemyReadout.short(_formation.tally.total_damage)
	_kills.text = str(_formation.tally.kills)
	if _formation.effect is ChargedCombo:
		_charge.value = (_formation.effect as ChargedCombo).charge


static func _facts_of(formation: Formation) -> Array[PackedStringArray]:
	if formation.effect != null:
		return formation.effect.facts()
	var effect := formation.recipe.link_scene.instantiate() as ComboEffect
	effect.formation = formation
	var facts := effect.facts()
	effect.free()
	return facts


func _show_facts(facts: Array[PackedStringArray]) -> void:
	if facts == _facts_shown:
		return
	_facts_shown = facts
	Ui.clear(_facts)
	for fact in facts:
		Ui.stat(_facts, fact[0]).text = fact[1]
