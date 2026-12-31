class_name MapBuilderSettings
extends Resource

const PATH := "res://resources/map_builder/settings.tres"

## The kinds of land a map can be. One with a recipe can be made up at random.
@export var lands: Array[Biome] = []
## Sizes for new maps and random ones.
@export var sizes: Array[MapSize] = []
## What stands on the hexes painted with a landmark.
@export var landmarks: Array[LandmarkKind] = []
## The waves when a map is tried out.
@export var waves: WaveProfile


static func current() -> MapBuilderSettings:
	return load(PATH)


func land(id: StringName) -> Biome:
	for each in lands:
		if each.id == id:
			return each
	return lands[0]


func land_of(island: Island) -> Biome:
	for each in lands:
		if each.look == island.look:
			return each
	return lands[0]
