@tool
class_name HexFeature
extends Resource
## Something scattered over the hexes it is painted on: trees for a forest,
## boulders for rocks. MapGenerator places the items; where they go depends only
## on the hex and the item's number, so repainting the map elsewhere never
## shuffles them.

## A feature can also make its hexes a site the road can connect to.
enum Site {
	NONE,
	SETTLEMENT,
	## Every hex of it is a landmark of its own, which the road runs past
	## instead of into (see LandmarkSystem). `mesh` only marks it in the editor.
	LANDMARK
}

enum Region {
	NONE,
	FOREST,
	GRASSLAND,
	ROCKFIELD,
	MOUNTAINS,
	WETLAND,
	DESERT,
	TUNDRA
}

## What the board's ground looks like under a feature or region.
enum Ground {
	GRASS,
	FOREST,
	ROCK,
	DIRT,
	FIELD,
	SAND,
	SNOW,
	LAVA
}

## How the board places `models`.
enum Layout {
	## Spread over the whole region.
	SCATTER,
	## In rows along the edges where its ground ends (hedges).
	EDGES = 2
}

@export var display_name: String = "Feature"

@export var site: Site = Site.NONE
@export var region: Region = Region.NONE
## The ground on its hexes.
@export var ground: Ground = Ground.GRASS
## Nothing can be built on it: no road, no tower. Only a bridge gets over it (lava).
@export var is_barrier: bool = false
## Deep snow lies here, this deep (a part of hex_size; see DeepSnow).
@export_range(0.0, 1.0, 0.01) var snow_depth: float = 0.0
## White shape on a site's token on the strategy map.
@export var map_icon: Texture2D

@export var reward: int = 0
## Defenders: this many, plus some for every cell.
@export var garrison_base: int = 0
@export var garrison_per_cell: int = 5
## Its defenders are at least as tough as the enemies of this wave, however
## early it is besieged.
@export_range(0, 100) var garrison_wave: int = 0
@export var capital: bool = false
## The item, for a feature with a single simple one. Regions can use `models`
## instead.
@export var mesh: Mesh
@export_range(0, 64) var min_count: int = 3
@export_range(0, 64) var max_count: int = 6
@export var min_scale: float = 0.8
@export var max_scale: float = 1.2
@export var random_turn: bool = true
@export_range(0.1, 1.0) var spread: float = 0.85
@export_range(0.0, 0.5) var color_variation: float = 0.15

## What the region does to towers and enemies in it (see RegionEffects).
@export var rules: Array[RegionRule] = []
## How roads look in this region (see RoadStyle). None: RoadBuilder's.
@export var road_style: RoadStyle

@export_group("Region scatter")
## What grows in the region: several kinds mixed, each with cheaper meshes for
## further away (see SceneryModel). Used instead of `mesh` when not empty.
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


## What to place: `models`, or `mesh` as a model of its own.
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
