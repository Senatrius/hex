class_name TutorialGuide
extends CanvasLayer
## Shows the island's Tutorial: the step the player is at, with what it is about
## outlined on the map. Nothing is locked meanwhile, and steps done early are
## passed over. The player can put it away for the rest of the game.
##
## Where steps come by cue (Tutorial.by_cue), they are tips: each comes up once,
## when what it is about does, until it is done or the player has read it.
## Placeholder until there is a proper HUD.
##
## Scene setup: a node with this script in the main scene.

@export var road_builder: RoadBuilder
@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder

@export var camera: RtsCamera
@export var landmark_system: LandmarkSystem
@export var settlement_growth: SettlementGrowth
@export var formation_system: FormationSystem
@export var road_works: RoadWorks

@export var mark_color := Color(0.35, 1.0, 1.0)
## Width of the marks, as a part of a hex.
@export_range(0.01, 0.5) var mark_width: float = 0.16

const WIDTH := 290.0
const CHECK_SECONDS := 0.2
## How many hexes from the road's end a chest or landmark is worth a tip.
const NEAR := 3
## Water wider than this many hexes is no crossing to tell about.
const WIDEST_CROSSING := 4
## What the HUD covers at the screen's edges, in pixels: left, top, right, bottom.
const COVERED := Vector4(330.0, 130.0, 40.0, 110.0)

## Set by IslandScene, before anything is ready. None: no tutorial here.
var tutorial: Tutorial
## The step the player is at. With tips, the one shown, or -1.
var step := 0
## Put away by the player.
var is_off := false

## Tips done or read, by their number.
var _done: Dictionary[int, bool] = {}
var _panel: PanelContainer
var _count: Label
var _text: Label
var _sketch: RecipeSketch
var _read: Button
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
	if tutorial.by_cue and _done.is_empty():
		step = -1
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
	if tutorial == null or is_off:
		return true
	return _done.size() >= tutorial.steps.size() if tutorial.by_cue else step >= tutorial.steps.size()


func _look() -> void:
	if tutorial.by_cue:
		_pick_tip()
	else:
		while not is_over() and _is_done(tutorial.steps[step]):
			step += 1
	var is_shown := not is_over() and step >= 0
	_panel.visible = is_shown
	if not is_shown:
		_shown_step = -1
		_mark([])
		return
	var now := tutorial.steps[step]
	_count.text = "Tip" if tutorial.by_cue else "Step %d of %d" % [step + 1, tutorial.steps.size()]
	_text.text = now.text
	_read.visible = tutorial.by_cue
	_sketch.visible = now.recipe != null
	if _sketch.recipe != now.recipe:
		_sketch.recipe = now.recipe
	_mark(_hexes_of(tutorial.steps[step]))
	if _shown_step != step:
		_shown_step = step
		_bring_into_view()


## The tip shown stays until it is done; then the first whose time has come.
func _pick_tip() -> void:
	for i in tutorial.steps.size():
		if not _done.has(i) and _is_done(tutorial.steps[i]):
			_done[i] = true
	if step >= 0 and not _done.has(step):
		return
	step = -1
	for i in tutorial.steps.size():
		if not _done.has(i) and _has_come(tutorial.steps[i]):
			step = i
			return


func _on_read() -> void:
	if tutorial.by_cue and step >= 0:
		_done[step] = true
		_look()


func _has_come(tip: TutorialStep) -> bool:
	var road := road_builder.network
	if tip.cue == TutorialStep.Cue.ALWAYS:
		return true
	if road == null:
		return false
	var grid := road_builder.map.grid
	match tip.cue:
		TutorialStep.Cue.WAVE:
			return wave_spawner.wave + 1 >= tip.cue_amount
		TutorialStep.Cue.WATER_AHEAD:
			return road.open_exits().any(_is_at_crossing)
		TutorialStep.Cue.CLIFF_AHEAD:
			return road.open_exits().any(func(exit: RoadNetwork.Exit) -> bool:
				var next := exit.target + HexGrid.DIRECTIONS[exit.direction]
				return grid.get_height(exit.target) > 0 and (grid.is_cliff(exit.cell, exit.target)
						or (grid.get_height(next) > 0 and grid.is_cliff(exit.target, next))))
		TutorialStep.Cue.FOREST_AHEAD:
			return _ahead().any(_is_dense_forest)
		TutorialStep.Cue.CHEST_NEAR:
			return _nearest_landmark(true, NEAR) != null
		TutorialStep.Cue.LANDMARK_NEAR:
			return _nearest_landmark(false, NEAR) != null
		TutorialStep.Cue.HOLDS_SETTLEMENT:
			return not road.captured.is_empty()
		TutorialStep.Cue.CHEST_OPENED:
			return landmark_system.chests().any(func(chest: Chest) -> bool: return chest.opened)
		TutorialStep.Cue.TOWER_LEVEL:
			return _has_tower_of(tip.cue_amount)
	return false


## Whether water lies ahead of `exit` with land not far behind it, rather than
## the open sea.
func _is_at_crossing(exit: RoadNetwork.Exit) -> bool:
	var grid := road_builder.map.grid
	var step := HexGrid.DIRECTIONS[exit.direction]
	var is_wet := false
	for i in WIDEST_CROSSING + 2:
		var hex := exit.target + step * i
		if not grid.has_hex(hex):
			return false
		if grid.get_height(hex) <= 0:
			is_wet = true
		elif is_wet:
			return true
		elif i >= 1:
			# Not ahead yet.
			return false
	return false


## The hexes the road's open ends point at, and the ones after those.
func _ahead() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for exit in road_builder.network.open_exits():
		hexes.append(exit.target)
		hexes.append(exit.target + HexGrid.DIRECTIONS[exit.direction])
	return hexes


## Where towers see less far.
func _is_dense_forest(hex: Vector2i) -> bool:
	var map := road_builder.map
	if not map.region_cells.has(hex):
		return false
	var region := map.map_regions[map.region_cells[hex]]
	return region.definition.ground == HexFeature.Ground.FOREST and region.size() >= 6


## The closed chest, or the sleeping landmark, nearest to where the road ends
## and at most `reach` hexes from there. Null if there is none.
func _nearest_landmark(is_chest: bool, reach: int) -> Landmark:
	var nearest: Landmark = null
	var least := reach + 1
	for hex in landmark_system.landmarks:
		var landmark := landmark_system.landmarks[hex]
		if (landmark is Chest) != is_chest or landmark.awake:
			continue
		for exit in road_builder.network.open_exits():
			var away := HexGrid.distance(hex, exit.cell)
			if away < least:
				least = away
				nearest = landmark
	return nearest


func _has_tower_of(level: int) -> bool:
	return tower_builder.towers.values().any(func(tower: Tower) -> bool: return tower.level >= level)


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
			return _has_tower_of(at.amount)
		TutorialStep.Goal.CAPTURE_SETTLEMENT:
			return _sites(false).any(func(site: MapSite) -> bool: return road.captured.has(site.index))
		TutorialStep.Goal.CONNECT_CAPITAL:
			return _sites(true).any(func(site: MapSite) -> bool: return _is_connected(site))
		TutorialStep.Goal.CAPTURE_CAPITAL:
			return _sites(true).any(func(site: MapSite) -> bool: return road.captured.has(site.index))
		TutorialStep.Goal.LAY_BRIDGE:
			return road.nodes().any(func(cell: RoadNetwork.Cell) -> bool: return cell.deck)
		TutorialStep.Goal.LAY_LADDER:
			return road.nodes().any(func(cell: RoadNetwork.Cell) -> bool:
				return cell.previous != null and not cell.deck and not cell.previous.deck \
						and road_builder.map.grid.is_cliff(cell.previous.hex, cell.hex))
		TutorialStep.Goal.OPEN_CHEST:
			return landmark_system.chests().any(func(chest: Chest) -> bool: return chest.opened)
		TutorialStep.Goal.PLACE_ROAD_WORK:
			return not road_works.placed.is_empty()
		TutorialStep.Goal.BUILD_BUILDING:
			return not settlement_growth.all_placed().is_empty()
		TutorialStep.Goal.WAKE_LANDMARK:
			return landmark_system.landmarks.values().any(func(landmark: Landmark) -> bool:
				return landmark.awake and not landmark is Chest)
		TutorialStep.Goal.FORM_RECIPE:
			return not formation_system.formations.is_empty()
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
		TutorialStep.Mark.CHEST, TutorialStep.Mark.LANDMARK:
			# Wherever the road went since.
			var landmark := _nearest_landmark(at.mark == TutorialStep.Mark.CHEST, 1000)
			if landmark != null:
				hexes.append(landmark.hex)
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
	return {"step": step, "is_off": is_off, "done": _done.keys()}


func load_state(state: Dictionary) -> void:
	step = state["step"]
	is_off = state["is_off"]
	for tip: int in state.get("done", []):
		_done[tip] = true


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
	_sketch = RecipeSketch.new()
	_sketch.visible = false
	box.add_child(_sketch)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_read = _add_button(buttons, "Got it", _on_read)
	_add_button(buttons, "No more tips" if tutorial.by_cue else "I know this already", _put_away)


func _add_button(box: Container, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(pressed)
	box.add_child(button)
	return button
