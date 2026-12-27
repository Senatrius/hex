class_name TutorialGuide
extends CanvasLayer
## Shows the island's Tutorial: the step the player is at, with what it is about
## outlined on the map. Nothing is locked meanwhile, and steps done early are
## passed over. The player can put it away for the rest of the game.
## Placeholder until there is a proper HUD.
##
## Scene setup: a node with this script in the main scene.

@export var road_builder: RoadBuilder
@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder

@export var camera: RtsCamera

@export var mark_color := Color(0.35, 1.0, 1.0)
## Width of the marks, as a part of a hex.
@export_range(0.01, 0.5) var mark_width: float = 0.16

const WIDTH := 290.0
const CHECK_SECONDS := 0.2
## What the HUD covers at the screen's edges, in pixels: left, top, right, bottom.
const COVERED := Vector4(330.0, 130.0, 40.0, 110.0)

## Set by IslandScene, before anything is ready. None: no tutorial here.
var tutorial: Tutorial
## The step the player is at.
var step := 0
## Put away by the player.
var is_off := false

var _panel: PanelContainer
var _count: Label
var _text: Label
var _marks: MeshInstance3D
var _material: MarkMaterial
var _marked: Array[Vector2i] = []
## The step whose mark the camera has been shown.
var _shown_step := -1
var _check_in := 0.0


func _ready() -> void:
	if tutorial == null:
		set_process(false)
		return
	_build_ui()
	_marks = MeshInstance3D.new()
	_marks.layers |= ZoomScale.MAP_LAYER
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = HexBand.material()
	_marks.material_override = _material
	add_child(_marks)


func _process(delta: float) -> void:
	delta = GameSpeed.real_seconds(delta)
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_SECONDS
		_look()
	# Breathing, to catch the eye.
	var glow := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.004)
	_material.color = Color(1.0, 1.0, 1.0, glow)


func is_over() -> bool:
	return tutorial == null or is_off or step >= tutorial.steps.size()


func _look() -> void:
	while not is_over() and _is_done(tutorial.steps[step]):
		step += 1
	_panel.visible = not is_over()
	if is_over():
		_mark([])
		return
	_count.text = "Step %d of %d" % [step + 1, tutorial.steps.size()]
	_text.text = tutorial.steps[step].text
	_mark(_hexes_of(tutorial.steps[step]))
	if _shown_step != step:
		_shown_step = step
		_bring_into_view()


func _is_done(at: TutorialStep) -> bool:
	var road := road_builder.network
	if road == null:
		return false
	match at.goal:
		TutorialStep.Goal.PLACE_CAMP:
			return road.has_camp()
		TutorialStep.Goal.START_ROAD:
			return road.has_road()
		TutorialStep.Goal.LAY_PIECES:
			return road.addition_count() - RoadNetwork.FIRST_PIECE >= at.amount
		TutorialStep.Goal.BUILD_TOWERS:
			return tower_builder.towers.size() >= at.amount
		TutorialStep.Goal.CLEAR_WAVES:
			return wave_spawner.wave - int(wave_spawner.running) >= at.amount
		TutorialStep.Goal.CONNECT_SETTLEMENT:
			return _sites(false).any(func(site: MapSite) -> bool: return _is_connected(site))
		TutorialStep.Goal.LEVEL_TOWER:
			return tower_builder.towers.values().any(func(tower: Tower) -> bool: return tower.level >= at.amount)
		TutorialStep.Goal.CAPTURE_SETTLEMENT:
			return _sites(false).any(func(site: MapSite) -> bool: return road.captured.has(site.index))
		TutorialStep.Goal.CONNECT_CAPITAL:
			return _sites(true).any(func(site: MapSite) -> bool: return _is_connected(site))
		TutorialStep.Goal.CAPTURE_CAPITAL:
			return _sites(true).any(func(site: MapSite) -> bool: return road.captured.has(site.index))
	return false


func _hexes_of(at: TutorialStep) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	var road := road_builder.network
	match at.mark:
		TutorialStep.Mark.HEX:
			hexes.append(HexGrid.offset_to_axial(at.cell.x, at.cell.y))
		TutorialStep.Mark.ROAD_START:
			# Towards the nearest settlement, of those where it can start.
			var towards := _sites(false)
			var best := HexGrid.NO_HEX
			for direction in HexGrid.DIRECTIONS:
				var hex := road.camp + direction
				if road.can_start_road(hex) and (best == HexGrid.NO_HEX or towards.is_empty() \
						or HexGrid.distance(hex, towards[0].anchor()) < HexGrid.distance(best, towards[0].anchor())):
					best = hex
			if best != HexGrid.NO_HEX:
				hexes.append(best)
		TutorialStep.Mark.OPEN_ENDS:
			for exit in road.attach_exits():
				if road_builder.map.grid.has_hex(exit.target) and not hexes.has(exit.target):
					hexes.append(exit.target)
		TutorialStep.Mark.SETTLEMENT, TutorialStep.Mark.CAPITAL:
			for site in _sites(at.mark == TutorialStep.Mark.CAPITAL):
				hexes.append_array(site.cells)
	return hexes


func _sites(capital: bool) -> Array[MapSite]:
	return road_builder.map.sites.filter(
			func(site: MapSite) -> bool: return site.is_settlement() and site.is_capital() == capital)


func _is_connected(site: MapSite) -> bool:
	return road_builder.network.connected_sites().has(site.index)


func _mark(hexes: Array[Vector2i]) -> void:
	if hexes == _marked:
		return
	_marked = hexes
	_marks.visible = not hexes.is_empty()
	if hexes.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(mark_color)
	for hex in hexes:
		HexBand.add(st, road_builder.map.grid, hex, mark_width, 0.05 * road_builder.map.grid.hex_size)
	_marks.mesh = st.commit()
	_marks.global_transform = road_builder.map.global_transform


## Moves the camera to what is marked, if the player can't see it.
func _bring_into_view() -> void:
	if _marked.is_empty():
		return
	var grid := road_builder.map.grid
	var middle := Vector3.ZERO
	for hex in _marked:
		middle += grid.axial_to_world(hex) + Vector3.UP * grid.level_to_y(grid.get_height(hex))
	middle = road_builder.map.global_transform * (middle / _marked.size())
	var screen := get_viewport().get_visible_rect()
	var free := Rect2(COVERED.x, COVERED.y, screen.size.x - COVERED.x - COVERED.z,
			screen.size.y - COVERED.y - COVERED.w)
	if camera.is_position_behind(middle) or not free.has_point(camera.unproject_position(middle)):
		camera.glide_to(middle)


func _put_away() -> void:
	is_off = true
	_look()


func save_state() -> Dictionary:
	return {"step": step, "is_off": is_off}


func load_state(state: Dictionary) -> void:
	step = state["step"]
	is_off = state["is_off"]


func _build_ui() -> void:
	# In the middle of the left side.
	var screen := MarginContainer.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_theme_constant_override("margin_left", 16)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen)
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.visible = false
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.22, 0.25, 0.30, 0.94)
	back.border_color = mark_color
	back.border_width_left = 4
	back.set_corner_radius_all(4)
	back.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", back)
	screen.add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_count = Label.new()
	_count.modulate = mark_color
	box.add_child(_count)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH
	box.add_child(_text)
	var skip := Button.new()
	skip.text = "I know this already"
	skip.focus_mode = Control.FOCUS_NONE
	skip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	skip.pressed.connect(_put_away)
	box.add_child(skip)
