class_name IslandLook
extends Resource
## How an island looks, for those that aren't plain green: the ground and the
## sea, what grows where, the roads, the light and the weather. Anything left
## empty stays as the scenes have it.

@export var board: BoardStyle
## Instead of the Map's, in the same order, since maps are painted with their
## numbers.
@export var regions: Array[HexFeature] = []
@export var open_ground: HexFeature
@export var farmland: HexFeature
@export var road_style: RoadStyle

@export_group("Light")
@export var sun_color := Color(1.0, 0.95, 0.84)
@export_range(0.0, 4.0, 0.01) var sun_energy: float = 1.0
@export var ambient_color := Color(0.72, 0.82, 0.95)
@export_range(0.0, 4.0, 0.01) var ambient_energy: float = 0.55

@export_group("Weather")
## Added to the island's scene (see Weather).
@export var weather: PackedScene


## Has `map` build itself this way. Before it is ready.
func dress(map: MapGenerator) -> void:
	if board != null:
		map.board = board
	if not regions.is_empty():
		map.regions = regions
	if open_ground != null:
		map.open_ground = open_ground
	if farmland != null:
		map.farmland = farmland


func light(sun: DirectionalLight3D, sky: WorldEnvironment) -> void:
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	# A copy: the scene's own is shared by every island.
	sky.environment = sky.environment.duplicate()
	sky.environment.ambient_light_color = ambient_color
	sky.environment.ambient_light_energy = ambient_energy
	if board != null:
		sky.environment.background_color = board.deep
