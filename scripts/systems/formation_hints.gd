class_name FormationHints
extends Node3D

const REFRESH_SECONDS := 0.2
const NEAR := 0.5
const TOWER_COLOR := Color(0.66, 0.4, 1.0, 0.75)
const ROAD_COLOR := Color(1.0, 0.8, 0.3, 0.75)
const READY_COLOR := Color(1.0, 0.95, 0.6)
const READY_WIDTH := 0.09
const LIFT := 0.06


class Hint:
	var recipe: FormationRecipe
	var core := Vector2i.ZERO
	var towers := 0
	var missing_towers: Array[Vector2i] = []
	var missing_road: Array[Vector2i] = []
	var lacks: PackedStringArray = []


	func is_complete() -> bool:
		return missing_towers.is_empty() and missing_road.is_empty() and lacks.is_empty()


var system: FormationSystem

var _wait := 0.0
var _shown_key := 0
var _board_key := 0
var _hints: Array[Hint] = []


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_SECONDS
	if not _is_building():
		_show([], _ready_ones())
		return
	var key := _key_of_board()
	if key != _board_key:
		_board_key = key
		_hints.clear()
		for recipe in system.recipes:
			var hint := best_hint(recipe) if _concerns(recipe) else null
			if hint != null:
				_hints.append(hint)
	_show(_hints, _ready_ones())


func _ready_ones() -> Array[Formation]:
	var marked: Array[Formation] = []
	var used: Array[Tower] = []
	for offer in system.offers:
		if offer.members().any(func(tower: Tower) -> bool: return used.has(tower)):
			continue
		marked.append(offer)
		used.append_array(offer.members())
	return marked


func _key_of_board() -> int:
	var parts: Array = [_in_hand(), system.tower_builder.road_builder.network.nodes().size(),
			system.tower_builder.road_builder.network.addition_count()]
	for tower: Tower in system.tower_builder.towers.values():
		parts.append([tower.cell, tower.facing, tower.level, tower.formation != null])
	return hash(parts)


func _is_building() -> bool:
	var builder := system.tower_builder
	return builder.road_builder.network != null and (builder.placing >= 0
			or builder.road_builder.is_holding() or builder.selected_tower() != null)


func _in_hand() -> PackedScene:
	var builder := system.tower_builder
	if builder.placing >= 0:
		return builder.kinds[builder.placing].scene
	return load(builder.selected_tower().scene_file_path) if builder.selected_tower() != null else null


func _concerns(recipe: FormationRecipe) -> bool:
	var scene := _in_hand()
	return scene == null or recipe.core_scene == scene or recipe.slots.any(
			func(slot: FormationSlot) -> bool: return slot.tower_scene == scene)


func best_hint(recipe: FormationRecipe) -> Hint:
	var count := 1
	for slot in recipe.slots:
		if slot.need == FormationSlot.Need.TOWER:
			count += 1
	var best: Hint = null
	for tower: Tower in system.tower_builder.towers.values():
		if not system.can_take(tower, recipe):
			continue
		for orientation in FormationSystem.ORIENTATIONS:
			for at in _places(recipe, tower):
				for hex in (tower.hexes() if at != Vector2i.ZERO else [tower.cell]):
					var hint := _look(recipe, hex - FormationSystem.orient(at, orientation), orientation)
					if hint == null or hint.towers < count * NEAR:
						continue
					if best == null or hint.towers > best.towers or (hint.towers == best.towers
							and hint.missing_road.size() < best.missing_road.size()):
						best = hint
	return null if best != null and best.is_complete() else best


func _places(recipe: FormationRecipe, tower: Tower) -> Array[Vector2i]:
	var places: Array[Vector2i] = []
	if FormationSystem.is_kind(tower, recipe.core_scene):
		places.append(Vector2i.ZERO)
	for slot in recipe.slots:
		if slot.need == FormationSlot.Need.TOWER and not slot.touching \
				and FormationSystem.is_kind(tower, slot.tower_scene):
			places.append(slot.offset)
	return places


func _look(recipe: FormationRecipe, core: Vector2i, orientation: int) -> Hint:
	var hint := Hint.new()
	hint.recipe = recipe
	hint.core = core
	if not _look_at_tower(hint, core, recipe.core_scene, recipe.core_facing, orientation):
		return null
	for slot in recipe.slots:
		var hex := core + FormationSystem.orient(slot.offset, orientation)
		match slot.need:
			FormationSlot.Need.TOWER:
				if slot.touching:
					hint.lacks.append("%s right next to it" % Campaign.tower_name(slot.tower_scene))
				elif not _look_at_tower(hint, hex, slot.tower_scene, slot.facing, orientation):
					return null
			_:
				if system.is_road(hex):
					continue
				if not system.tower_builder.road_builder.network.can_build_on(hex):
					return null
				hint.missing_road.append(hex)
	return hint


func _look_at_tower(hint: Hint, hex: Vector2i, scene: PackedScene, facing: int,
		orientation: int) -> bool:
	var builder := system.tower_builder
	var tower: Tower = builder.occupied.get(hex)
	if tower == null:
		if not builder.is_open_for(hex, scene):
			return false
		hint.missing_towers.append(hex)
		return true
	if not system.can_take(tower, hint.recipe) or not FormationSystem.is_kind(tower, scene) \
			or not FormationSystem.faces(tower, facing, orientation):
		return false
	hint.towers += 1
	var level := "level %d" % hint.recipe.min_member_level
	if tower.level < hint.recipe.min_member_level and not hint.lacks.has(level):
		hint.lacks.append(level)
	return true


func _show(hints: Array[Hint], ready_ones: Array[Formation]) -> void:
	var key := hash([ready_ones.map(func(offer: Formation) -> Array:
			return [offer.recipe.display_name, offer.member_cells()]), hints.map(func(hint: Hint) -> Array: return [hint.recipe.display_name, hint.core,
			hint.missing_towers, hint.missing_road, hint.lacks])])
	if key == _shown_key:
		return
	_shown_key = key
	for child in get_children():
		child.queue_free()
	var grid := system.tower_builder.map.grid
	for offer in ready_ones:
		_border(grid, offer.member_cells())
	for hint in hints:
		for hex in hint.missing_towers:
			_glow(grid, hex, TOWER_COLOR)
		for hex in hint.missing_road:
			_glow(grid, hex, ROAD_COLOR)
		var words := hint.recipe.display_name
		if hint.missing_towers.is_empty() and hint.missing_road.is_empty():
			words += ": needs " + ", ".join(hint.lacks)
		else:
			words += "?"
		_label(grid, hint.core if hint.missing_towers.is_empty() else hint.missing_towers[0], words)


func _border(grid: HexGrid, hexes: Array[Vector2i]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(READY_COLOR)
	HexBand.add_outline(st, grid, hexes, READY_WIDTH, LIFT * grid.hex_size)
	var border := HexBand.node("Border")
	border.mesh = st.commit()
	add_child(border)
	border.global_transform = system.tower_builder.map.global_transform


func _glow(grid: HexGrid, hex: Vector2i, color: Color) -> void:
	var patch := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.82 * grid.hex_size
	mesh.bottom_radius = mesh.top_radius
	mesh.height = 0.01 * grid.hex_size
	mesh.radial_segments = 6
	mesh.rings = 1
	var material := MarkMaterial.new(color)
	mesh.material = material
	patch.mesh = mesh
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.rotation.y = PI / 6.0
	add_child(patch)
	patch.global_position = _spot(grid, hex)
	var tween := patch.create_tween().set_loops()
	tween.tween_property(material, "color:a", color.a * 0.45, 0.8).set_trans(Tween.TRANS_SINE)
	tween.tween_property(material, "color:a", color.a, 0.8).set_trans(Tween.TRANS_SINE)


func _label(grid: HexGrid, hex: Vector2i, words: String) -> void:
	var label := FloatingText.tag(words, Color(0.88, 0.8, 1.0))
	add_child(label)
	label.global_position = _spot(grid, hex) + Vector3.UP * 0.5 * grid.hex_size


func _spot(grid: HexGrid, hex: Vector2i) -> Vector3:
	var spot := grid.axial_to_world(hex)
	spot.y = grid.surface_y(Vector2(spot.x, spot.z), maxi(grid.get_height(hex), 0)) + LIFT * grid.hex_size
	return system.tower_builder.map.global_transform * spot
