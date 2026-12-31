class_name FormationPanel
extends CanvasLayer

@export var tower_builder: TowerBuilder
@export var formation_system: FormationSystem

const GAP := 8
const TOP := 160
const LIVE_SECONDS := 0.25

var _cards: Array[FormationCard] = []
var _column: VBoxContainer
var _live_in := 0.0


func _ready() -> void:
	var screen := Ui.overlay(self)
	screen.add_theme_constant_override("margin_right",
			TowerPanel.MARGIN + ceili(TowerPanel.OUTER_WIDTH) + GAP)
	screen.add_theme_constant_override("margin_top", TOP)
	_column = Ui.column(screen, GAP)
	_column.size_flags_horizontal = Control.SIZE_SHRINK_END
	_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tower_builder.refreshed.connect(_refresh)
	formation_system.changed.connect(_refresh)
	_refresh()


func _process(delta: float) -> void:
	_live_in -= GameSpeed.real_seconds(delta)
	if _live_in <= 0.0:
		_live_in = LIVE_SECONDS
		for card in _cards:
			if card.visible:
				card.refresh_live()


func _refresh() -> void:
	var shown: Array[Formation] = []
	var tower := null if tower_builder.is_placing() else tower_builder.selected_tower()
	if tower != null:
		if tower.formation != null:
			shown.append(tower.formation)
		shown.append_array(formation_system.offers_with(tower))
	while _cards.size() < shown.size():
		var card := FormationCard.new()
		card.pressed.connect(_on_pressed)
		_column.add_child(card)
		_cards.append(card)
	for i in _cards.size():
		_cards[i].visible = i < shown.size()
		if i < shown.size():
			_cards[i].show_formation(shown[i], formation_system.replaced_by(shown[i]))


func _on_pressed(formation: Formation) -> void:
	if formation_system.formations.has(formation):
		formation_system.take_apart(formation)
	else:
		formation_system.form(formation)
