class_name MapSite
extends RefCounted

const GRUNT: EnemyKind = preload("res://resources/enemies/grunt.tres")

var index: int
var feature: HexFeature
var cells: Array[Vector2i] = []
var grown: Array[Vector2i] = []
var kind_name := ""
var helps: Array[Texture2D] = []
var landmark: PackedScene
var income := 0
var raided_waves := 0
var reinforcements: Array[WaveGroup] = []
var note := ""


func kind() -> HexFeature.Site:
	return feature.site


func reward() -> int:
	return income


func is_settlement() -> bool:
	return feature.site == HexFeature.Site.SETTLEMENT


func is_capital() -> bool:
	return is_settlement() and feature.capital


func garrison() -> int:
	return army().reduce(func(sum: int, group: WaveGroup) -> int: return sum + group.count, 0)


func army() -> Array[WaveGroup]:
	var grunts := WaveGroup.new()
	grunts.kind = GRUNT
	grunts.count = feature.garrison_base + feature.garrison_per_cell * cells.size()
	var groups: Array[WaveGroup] = [grunts]
	for group in feature.army + reinforcements:
		WaveGroup.add(groups, group)
	return groups


func describe_army() -> String:
	return ", ".join(army().map(func(group: WaveGroup) -> String:
		return "%s x%d" % [group.kind.display_name, group.count]))


func garrison_toughness(wave: int) -> int:
	if feature.garrison_lead == null:
		return wave
	return wave + roundi(feature.garrison_lead.sample(wave))


func anchor() -> Vector2i:
	var lowest := cells[0]
	for hex in cells:
		if grown.has(hex):
			continue
		if hex.x < lowest.x or (hex.x == lowest.x and hex.y < lowest.y):
			lowest = hex
	return lowest


func heart(grid: HexGrid) -> Vector2i:
	var first := cells.filter(func(hex: Vector2i) -> bool: return not grown.has(hex))
	var middle := Vector3.ZERO
	for hex: Vector2i in first:
		middle += grid.axial_to_world(hex) / first.size()
	var best: Vector2i = first[0]
	for hex: Vector2i in first:
		if grid.axial_to_world(hex).distance_squared_to(middle) \
				< grid.axial_to_world(best).distance_squared_to(middle) - 0.001:
			best = hex
	return best


func centre(grid: HexGrid) -> Vector3:
	var sum := Vector3.ZERO
	for hex in cells:
		sum += grid.axial_to_world(hex)
	return sum / cells.size()
