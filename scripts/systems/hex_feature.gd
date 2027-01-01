@tool
class_name HexFeature
extends Resource

enum Site {
	NONE,
	SETTLEMENT,
	LANDMARK,
	CAMP
}

enum Ground {
	GRASS,
	FOREST,
	ROCK,
	DIRT,
	FIELD,
	SAND,
	SNOW,
	LAVA,
	WATER,
	ICE,
	RIVERBED
}

enum Layout {
	SCATTER,
	EDGES = 2
}

@export var display_name: String = "Feature"

@export var site: Site = Site.NONE
## The ground on its hexes.
@export var ground: Ground = Ground.GRASS
## How many hexes round it are overgrown with roots.
@export_range(0, 8) var roots: int = 0
## Nothing can be built on it: no road, no tower. Only a bridge gets over it (lava).
@export var is_barrier: bool = false
## Deep snow lies here, this deep (a part of hex_size; see DeepSnow).
@export_range(0.0, 1.0, 0.01) var snow_depth: float = 0.0
## White shape on a site's token on the strategy map.
@export var map_icon: Texture2D

@export var reward: int = 0
## Grunts that defend it: this many, plus some for every cell.
@export var garrison_base: int = 0
@export var garrison_per_cell: int = 5
## Who defends it besides the grunts, in the order they march out.
@export var army: Array[WaveGroup] = []
## How many waves ahead its defenders are, by the wave it is besieged in: 10 at
## wave 20 makes them as tough as the enemies of wave 30. None: as tough as
## that wave's own.
@export var garrison_lead: Curve
@export var capital: bool = false
## Marks a landmark in the editor.
@export var mesh: Mesh
@export_range(0, 64) var min_count: int = 3
@export_range(0, 64) var max_count: int = 6
@export var min_scale: float = 0.8
@export var max_scale: float = 1.2
@export var random_turn: bool = true
@export_range(0.0, 0.5) var color_variation: float = 0.15

## What the region does to towers in it (see RegionEffects).
@export var rules: Array[RegionRule] = []

@export_group("Region scatter")
## What grows in the region: several kinds mixed, each with cheaper meshes for
## further away (see SceneryModel).
@export var models: Array[SceneryModel] = []
@export var layout: Layout = Layout.SCATTER
## EDGES: gap between two in a row, as a part of hex_size.
@export_range(0.05, 1.0, 0.01) var spacing: float = 0.3
## A settlement's houses, streets and wall. Used instead of `models`.
@export var town: TownStyle
## Fields laid out by themselves on open land round each site, in hexes (see
## MapGenerator.farmland).
@export_range(0, 40) var fields: int = 0
## Regions spread their items over the whole region by position, not hex by
## hex: min_count to max_count is the density per hex, varying in patches of
## about this many hexes (thicker woods, clearings).
@export_range(0.25, 10.0, 0.05) var clump_size: float = 2.0
## Gathers items into the thick patches: 1 varies the density evenly, higher
## leaves most ground empty with a few clumps.
@export_range(1.0, 12.0, 0.1) var patchiness: float = 1.0
## Items thin out towards the region's edge over this distance (a part of
## hex_size), so it doesn't end on a hex edge. 0 = up to the edge.
@export_range(0.0, 1.5, 0.01) var edge_fade: float = 0.4
## How much sparser its items get over the last two hexes before the region
## ends: a single row of forest has only a few trees. 0 = just as thick.
@export_range(0.0, 1.0, 0.05) var thin_edges: float = 0.0

@export_group("Rendering")
## Whether the items cast shadows. Small, numerous items (grass) cost far more
## in the shadow pass than they add: turn it off for them.
@export var cast_shadows: bool = true
## Items stop being drawn this far from the camera (world units), a chunk at a
## time. 0: always drawn.
@export_range(0.0, 1000.0, 1.0, "or_greater") var draw_distance: float = 0.0
@export_group("")


func scenery_models() -> Array[SceneryModel]:
	if town != null:
		return town.models()
	if not models.is_empty():
		return models
	if mesh == null:
		return []
	var model := SceneryModel.new()
	model.mesh = mesh
	return [model]
