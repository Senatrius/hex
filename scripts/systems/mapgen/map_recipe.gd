class_name MapRecipe
extends Resource
## What kind of land MapMaker makes: how much of it, how high, how wet, and
## what lies on it. One per biome in resources/endless/. Shares are of the
## land, so the same recipe fits every size.

@export_group("Coast")
## How much of the map is land.
@export_range(0.1, 0.9, 0.01) var land: float = 0.4
## Hexes left as sea along the map's edges.
@export_range(1, 20) var border: int = 3
## How far the outline waves in and out, as a part of the map's half.
@export_range(0.0, 1.0, 0.01) var wave: float = 0.55
## The slimmest it gets: 1 is always round, 2 can be twice as long as wide.
@export_range(1.0, 2.0, 0.05) var longest: float = 1.6
## Land comes up, and goes down again, in chunks of this many hexes (on a map
## of 64 by 64; more on bigger ones). Big ones make plain blobs.
@export_range(5, 400) var chunk_least: int = 30
@export_range(5, 400) var chunk_most: int = 110
## How ragged the chunks are.
@export_range(0.0, 0.5, 0.01) var jitter: float = 0.25
## Share of the chunks that go down instead of up: bays and sounds.
@export_range(0.0, 0.4, 0.01) var sinking: float = 0.2
## How often it is one land, two with a sound between them, or a handful of
## isles, relative to each other.
@export_range(0.0, 10.0, 0.1) var one_land: float = 3.0
@export_range(0.0, 10.0, 0.1) var two_lands: float = 1.0
@export_range(0.0, 10.0, 0.1) var isles: float = 1.0

@export_group("Ground")
## Share that lies a cliff above the rest.
@export_range(0.0, 0.6, 0.01) var plateaus: float = 0.14
## Share under mountain ridges, their levels, and how far apart they are.
@export_range(0.0, 0.6, 0.01) var ridges: float = 0.10
@export_range(7, 40) var ridge_foot: int = 8
@export_range(8, 60) var ridge_top: int = 14
@export_range(8.0, 120.0, 1.0) var ridge_spacing: float = 42.0
## Volcanoes on a map of 64 by 64, and lava streams from each.
@export_range(0, 4) var volcanoes: int = 0
@export_range(0, 6) var streams: int = 3

@export_group("Water")
## Share cut away by rivers, and by lakes.
@export_range(0.0, 0.2, 0.005) var rivers: float = 0.025
@export_range(0.0, 0.3, 0.005) var lakes: float = 0.02
## A river has a ford every this many hexes, at least and at most.
@export_range(3, 60) var ford_least: int = 10
@export_range(3, 60) var ford_most: int = 17

@export_group("Cover")
## Share of the open valleys under each (mountains are always rocks).
@export_range(0.0, 1.0, 0.01) var woods: float = 0.24
@export_range(0.0, 1.0, 0.01) var rocks: float = 0.05
@export_range(0.0, 1.0, 0.01) var deep_snow: float = 0.0

@export_group("Places")
## Land hexes for each settlement, chest and landmark.
@export_range(50, 2000) var land_per_town: int = 330
@export_range(50, 2000) var land_per_chest: int = 380
@export_range(50, 2000) var land_per_landmark: int = 170
## The landmarks it has, by their number among the Map's features, dealt out
## in turn: one listed twice is twice as common.
@export var landmarks: PackedInt32Array = PackedInt32Array([4, 5, 6, 7, 8, 9])
