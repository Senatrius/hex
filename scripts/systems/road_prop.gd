class_name RoadProp
extends Resource
## Something by the roadside: rocks dotted along it, or a fence running beside
## it (see RoadProps). A RoadStyle lists its props, so each region's roads can
## have their own. Props are authored at the same scale as the style's road
## mesh (a fence that looks right next to one road piece in Blender looks
## right in the game). Only plain road gets props: not bridges, ladders, forks,
## the camp or settlements.

enum Layout {
	## Single items here and there (rocks, bushes, signs).
	SCATTER,
	## A run of segments along the road with a post at every joint (fences).
	LINE,
}

enum Sides {
	## Each side of the road decides on its own.
	BOTH,
	## Only ever one side of the road at a time.
	ONE,
}

enum Axis { X, Z }

@export var layout: Layout = Layout.SCATTER
## One is picked at random for each item (or each fence segment).
@export var meshes: Array[Mesh] = []
## LINE: stands at every joint and at both ends of a run.
@export var post_mesh: Mesh
## LINE: the axis the segment meshes run along.
@export var segment_axis: Axis = Axis.X

@export_group("Where")
## Roughly the share of the roadside that has this prop.
@export_range(0.0, 1.0, 0.01) var chance: float = 0.3
## Size of the patches the prop comes in, in hexes: bigger means longer fence
## runs and longer stretches without.
@export_range(0.25, 10.0, 0.05) var clump_size: float = 3.0
@export var sides: Sides = Sides.BOTH
## How far from the middle of the road, as a part of hex_size (the road is
## RoadBuilder.road_width wide; a hex is about 0.87 from middle to edge).
@export_range(0.0, 0.45, 0.01) var side_offset: float = 0.3
## SCATTER: each item a random bit further out, up to this (part of hex_size).
@export_range(0.0, 0.3, 0.01) var side_jitter: float = 0.05
## SCATTER: items per side of a road cell, where the prop is.
@export_range(1, 8) var min_count: int = 1
@export_range(1, 8) var max_count: int = 2

@export_group("Look")
@export_range(0.05, 4.0, 0.01) var min_scale: float = 0.8
@export_range(0.05, 4.0, 0.01) var max_scale: float = 1.2
## SCATTER: turn each item at random.
@export var random_turn: bool = true
@export var cast_shadows: bool = true
## Replaces the meshes' own materials.
@export var material: Material
@export_group("")
