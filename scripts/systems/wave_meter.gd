class_name WaveMeter
extends CanvasLayer
## Shows the waves to come, the next at the top: what enemies each brings, how
## many, and the island's event if it is there then. Hover over a wave for what
## its enemies are like; the mouse wheel looks further ahead. The waves are
## known however far ahead (see WavePlan), so this only reads them.
##
## Placeholder UI. What a real one needs is WaveSpawner.coming_groups(),
## WaveSpawner.enemy_level() and IslandEvent.covers().

@export var wave_spawner: WaveSpawner
@export var island_events: IslandEvents
## Waves shown at a time.
@export_range(1, 20) var shown: int = 6
## How far ahead the mouse wheel can look, in waves.
@export_range(1, 200) var furthest: int = 50
@export var boss_color := Color(1.0, 0.5, 0.42)

const ROW_HEIGHT := 30.0
const ICON_SIZE := 22.0
## Between one kind of enemy and the next.
const GAP := 12.0
## How far below the middle of the screen it ends: clear of the tower buttons
## above it, with the chest counter right under it (RoadWorks.TOP).
const BOTTOM := 62.0

var _rows: VBoxContainer
## Waves looked ahead past the next.
var _ahead := 0
## What is shown at the moment, so it is only made again when that changes.
var _key: Array = []


func _ready() -> void:
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	_rows.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_rows.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_rows.offset_top = BOTTOM
	_rows.offset_bottom = BOTTOM
	add_child(_rows)
	var refresh := func(_wave: int = 0) -> void: _refresh.call_deferred()
	wave_spawner.wave_started.connect(refresh)
	wave_spawner.wave_finished.connect(func(_wave: int) -> void:
		_ahead = 0
		_refresh.call_deferred())
	wave_spawner.waves_changed.connect(refresh)
	wave_spawner.closed_ends_changed.connect(refresh)
	wave_spawner.road_builder.road_changed.connect(refresh)
	# After a saved game has loaded.
	_refresh.call_deferred()


## The first wave shown: the one under way, or the next.
func first_wave() -> int:
	return maxi(wave_spawner.wave + (0 if wave_spawner.running else 1), 1) + _ahead


func _refresh() -> void:
	var waves: Array[Array] = []
	var key: Array = [wave_spawner.running]
	for number in range(first_wave(), first_wave() + shown):
		var groups := wave_spawner.coming_groups(number)
		waves.append([number, groups])
		key.append(number)
		for group in groups:
			key.append([group.kind, group.count])
	if key == _key:
		return
	_key = key
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for wave in waves:
		_rows.add_child(_make_row(wave[0], wave[1]))


func _make_row(number: int, groups: Array) -> Control:
	var is_now := wave_spawner.running and number == wave_spawner.wave
	var event := _event_in(number)
	var row := PanelContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.tooltip_text = _describe(number, groups, event)
	row.gui_input.connect(_on_row_input)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.14, 0.2, 0.9 if number == first_wave() and _ahead == 0 else 0.7)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8.0
	style.content_margin_right = 10.0
	if is_now or event != null:
		style.border_width_left = 4
		style.border_color = Color.WHITE if is_now else event.color
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = ROW_HEIGHT
	line.add_theme_constant_override("separation", int(GAP))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var name_tag := _text("Now" if is_now else str(number))
	name_tag.custom_minimum_size.x = 30.0
	line.add_child(name_tag)
	for group: WaveGroup in groups:
		var color := Color.WHITE
		if group.kind != null and (group.kind.guards_bosses or group.kind.stat(&"boss")):
			color = boss_color
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(pair)
		if group.kind != null and group.kind.icon != null:
			pair.add_child(_picture(group.kind.icon, color))
		var count := _text(str(group.count) if group.kind == null or group.kind.icon != null
				else "%d %s" % [group.count, group.kind.display_name])
		count.modulate = color
		pair.add_child(count)
	if event != null and event.icon != null:
		line.add_child(_picture(event.icon, event.color))
	return row


func _on_row_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_ahead = mini(_ahead + 1, maxi(furthest - shown, 0))
	elif button.button_index == MOUSE_BUTTON_WHEEL_UP:
		_ahead = maxi(_ahead - 1, 0)
	else:
		return
	_rows.accept_event()
	_refresh.call_deferred()


func _event_in(number: int) -> IslandEvent:
	var event := island_events.event
	return event if event != null and event.covers(number) else null


## Everything there is to know about wave `number`.
func _describe(number: int, groups: Array, event: IslandEvent) -> String:
	var level := wave_spawner.enemy_level(number)
	var lines: PackedStringArray = ["Wave %d%s" % [number, ", enemies level %d" % level if level > 1 else ""]]
	for group: WaveGroup in groups:
		var name := group.kind.display_name if group.kind != null else "Enemy"
		var line := "%d %s%s" % [group.count, name, "" if group.count == 1 else "s"]
		var defences := group.kind.defences(wave_spawner.balance) if group.kind != null else ""
		lines.append(line if defences.is_empty() else "%s: %s" % [line, defences])
	if event != null:
		lines.append("\n%s: %s" % [event.display_name, event.description])
	if level > 1:
		lines.append("\nTowers below level %d do %d%% less damage to them for every level missing (%d%% at most)."
				% [level, roundi(Damage.LEVEL_LOSS * 100.0), roundi(Damage.MOST_LEVEL_LOSS * 100.0)])
	return "\n".join(lines)


func _text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _picture(texture: Texture2D, color: Color) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.modulate = color
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture
