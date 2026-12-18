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
	TREASURE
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

@export var display_name: String = "Feature"

@export var site: Site = Site.NONE
@export var region: Region = Region.NONE

@export var reward: int = 0
@export var garrison_per_cell: int = 5
@export var capital: bool = false
@export var renown: int = 2
@export var renown_if_declined: int = 3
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
## Regions spread their items over the whole region by position, not hex by
## hex: min_count to max_count is the density per hex, varying in patches of
## about this many hexes (thicker woods, clearings).
@export_range(0.25, 10.0, 0.05) var clump_size: float = 2.0
## Items thin out towards the region's edge over this distance (a part of
## hex_size), so it doesn't end on a hex edge. 0 = up to the edge.
@export_range(0.0, 1.5, 0.01) var edge_fade: float = 0.4
## Steepest ground an item stands on, in degrees (smooth style; the other
## styles keep to flat ground).
@export_range(0.0, 60.0, 1.0) var max_slope: float = 20.0
@export_group("")
