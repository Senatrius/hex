class_name EndlessScreen
extends ColorRect

const PANEL_WIDTH := 340.0
const SEEDS := 1000000

var mode: EndlessMode
var map_scene: PackedScene

var _biome: Biome
var _size: MapSize
var _island: EndlessIsland
var _saved: EndlessIsland
var _task := -1
var _made: EndlessIsland
var _is_stale := false

var _picture: MeshInstance2D
var _frame: Control
var _making: Label
var _seed: LineEdit
var _summary: Label
var _facts: Label
var _play: Button
var _resume: Button
var _warning: Label
var _biome_buttons: Dictionary[Biome, Button] = {}
var _size_buttons: Dictionary[MapSize, Button] = {}


func _init(p_mode: EndlessMode, p_map_scene: PackedScene) -> void:
	mode = p_mode
	map_scene = p_map_scene


func _ready() -> void:
	color = Color(0.17, 0.33, 0.45)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_biome = mode.biomes[0]
	_size = mode.sizes[mode.sizes.size() / 2]
	_build_ui()
	set_process(false)
	hide()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	set_process(false)
	if _is_stale:
		_make()
	else:
		_show_island(_made)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()


func open() -> void:
	show()
	_saved = mode.saved_island()
	_resume.visible = _saved != null
	_warning.visible = _saved != null
	if _saved != null:
		_resume.text = "Continue %s, wave %d" % [_saved.display_name, IslandSave.saved_wave(_saved)]
	if _seed.text.is_empty():
		_reroll()
	else:
		_make()


func pick_biome(biome: Biome) -> void:
	_biome = biome
	_make()


func pick_size(size: MapSize) -> void:
	_size = size
	_make()


func _reroll() -> void:
	_seed.text = str(randi() % SEEDS)
	_make()


func _make() -> void:
	for biome in _biome_buttons:
		_biome_buttons[biome].set_pressed_no_signal(biome == _biome)
	for size in _size_buttons:
		_size_buttons[size].set_pressed_no_signal(size == _size)
	_summary.text = _biome.summary
	_island = null
	_play.disabled = true
	_making.show()
	_picture.modulate.a = 0.4
	if _task >= 0:
		_is_stale = true
		return
	_is_stale = false
	var biome := _biome
	var size := _size
	var map_seed := _seed.text.strip_edges()
	_task = WorkerThreadPool.add_task(func() -> void: _made = mode.make_island(biome, size, map_seed))
	set_process(true)


func _show_island(island: EndlessIsland) -> void:
	_island = island
	_play.disabled = false
	_making.hide()
	var generator := map_scene.instantiate() as MapGenerator
	island.set_up(generator)
	_picture.mesh = IslandPicture.build(island.map_data, generator)
	generator.free()
	_picture.modulate.a = 1.0
	_place_picture()
	var best := EndlessRecords.best_wave(island.biome, island.map_size)
	_facts.text = "%d capitals.   %s" % [island.map_size.capitals,
			"Best: wave %d" % best if best > 0 else "Not played yet."]


func _place_picture() -> void:
	if _picture.mesh == null:
		return
	var box := _picture.mesh.get_aabb().size
	if box.x <= 0.0 or box.y <= 0.0:
		return
	_picture.position = _frame.size * 0.5
	_picture.scale = Vector2.ONE * minf(_frame.size.x / box.x, _frame.size.y / box.y) * 0.94


func _start() -> void:
	if _island == null:
		return
	IslandSave.erase_of(_island)
	IslandScene.play(get_tree(), _island)


func _build_ui() -> void:
	var margin := Ui.margin(self, 24)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := Ui.row(margin, 32)

	_frame = Control.new()
	_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.clip_contents = true
	_frame.resized.connect(_place_picture)
	page.add_child(_frame)
	_picture = MeshInstance2D.new()
	_frame.add_child(_picture)
	_making = Ui.label(_frame, "Making the island...")
	_making.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_making.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var column := Ui.column(page, 8)
	column.custom_minimum_size.x = PANEL_WIDTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.label(column, "Endless", 28)
	_add_text(column, "Hold out for as long as the camp stands. Every capital you take makes the waves tougher and their enemies pay more.")

	Ui.label(column, "Land", 18)
	var biomes := GridContainer.new()
	biomes.columns = 2
	column.add_child(biomes)
	for biome in mode.biomes:
		_biome_buttons[biome] = _add_choice(biomes, biome.display_name, pick_biome.bind(biome))
	_summary = _add_text(column, "")
	_summary.custom_minimum_size.y = 44.0
	Ui.label(column, "Size", 18)
	var sizes := Ui.row(column)
	for size in mode.sizes:
		_size_buttons[size] = _add_choice(sizes, size.display_name, pick_size.bind(size))
	Ui.label(column, "Seed", 18)
	var row := Ui.row(column)
	_seed = LineEdit.new()
	_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed.max_length = 24
	_seed.placeholder_text = "A number or a word"
	_seed.text_submitted.connect(func(_text: String) -> void: _seed.release_focus())
	_seed.focus_exited.connect(_make)
	row.add_child(_seed)
	Ui.button(row, "Another", _reroll)

	_facts = Ui.label(column)
	_play = Ui.button(column, "Play this island", _start)
	_warning = _add_text(column, "This ends the game in progress:")
	_resume = Ui.button(column, "", func() -> void: IslandScene.play(get_tree(), _saved))
	Ui.button(column, "Back to the sea", hide)


func _add_choice(box: Container, text: String, on_pressed: Callable) -> Button:
	var button := Ui.button(box, text, on_pressed)
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _add_text(column: Container, text: String) -> Label:
	var label := Ui.paragraph(column, text, PANEL_WIDTH)
	label.modulate = Color(1.0, 1.0, 1.0, 0.75)
	return label
