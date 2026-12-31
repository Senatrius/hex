class_name MapSite
extends RefCounted

var index: int
var feature: HexFeature
var cells: Array[Vector2i] = []
var grown: Array[Vector2i] = []
var kind_name := ""
var helps: Array[Texture2D] = []
var landmark: PackedScene
var income := 0
var raided_waves := 0
var extra_garrison := 0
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
	return own_garrison() + extra_garrison


func own_garrison() -> int:
	return feature.garrison_base + feature.garrison_per_cell * cells.size()


func garrison_toughness(wave: int) -> int:
	return maxi(wave, feature.garrison_wave)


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
