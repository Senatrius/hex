class_name MapSite
extends RefCounted
## A settlement on the map: hexes painted with the same site
## feature (see HexFeature.site) that touch each other. Found by MapGenerator.

## Its number in MapGenerator.sites.
var index: int
var feature: HexFeature
var cells: Array[Vector2i] = []
## Those of `cells` it grew into during the game (see MapGenerator.grow_site()).
var grown: Array[Vector2i] = []
## What kind of settlement it is ("Forge"), for its label; empty for none.
## Set by RewardSystem, which keeps what each kind offers. (Only a name: map
## data must not refer to gameplay scripts, or loading them goes in a circle.)
var kind_name := ""
## Icons of the towers its buildings help. Set by RewardSystem too.
var helps: Array[Texture2D] = []
## What stands on its square, by its kind; none for its TownStyle's. Set by
## RewardSystem too.
var landmark: PackedScene
## Gold it pays after every wave once it is held (see GameBalance). Set by
## IslandScene.
var income := 0
## Waves a raided settlement still pays no gold for, nor do its buildings work
## (see WaveSpawner raids).
var raided_waves := 0
## Defenders on top of its own, and what else its label says about them: set
## by CapitalDefence.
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


## Defenders that come out when it is besieged.
func garrison() -> int:
	return own_garrison() + extra_garrison


## Its garrison without extra_garrison.
func own_garrison() -> int:
	return feature.garrison_base + feature.garrison_per_cell * cells.size()


## The wave whose enemies its defenders are as tough as, besieged in wave `wave`.
func garrison_toughness(wave: int) -> int:
	return maxi(wave, feature.garrison_wave)


## Its lowest cell (smallest q, then r): a fixed spot to tell sites apart by,
## whichever order its cells were found in and however it grows.
func anchor() -> Vector2i:
	var lowest := cells[0]
	for hex in cells:
		if grown.has(hex):
			continue
		if hex.x < lowest.x or (hex.x == lowest.x and hex.y < lowest.y):
			lowest = hex
	return lowest


## The hex nearest its middle, not counting what it grew into.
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


## A spot in the middle of it, in map-space X/Z.
func centre(grid: HexGrid) -> Vector3:
	var sum := Vector3.ZERO
	for hex in cells:
		sum += grid.axial_to_world(hex)
	return sum / cells.size()
