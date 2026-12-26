class_name EndlessMode
extends Resource
## The endless mode: islands made up on the spot, played until the camp falls.
## Which kinds and sizes there are to pick from, and the waves on them.

@export var biomes: Array[Biome] = []
@export var sizes: Array[MapSize] = []
## Its wave_seed is set from the map's.
@export var waves: WaveProfile


## The island of that kind, size and seed: the same three always give the same
## one. Making the map takes a moment, but
## it can be done on a worker thread.
func make_island(biome: Biome, size: MapSize, map_seed: String) -> EndlessIsland:
	var island := EndlessIsland.new(biome, size, map_seed, waves)
	island.map_data = MapMaker.make(biome.recipe, size.hexes, size.capitals, hash([biome.id, map_seed]))
	return island


## The island of the game in progress, or null.
func saved_island() -> EndlessIsland:
	var origin := IslandSave.saved_origin(EndlessIsland.ID)
	var found_biome := biomes.filter(func(biome: Biome) -> bool: return biome.id == origin.get("biome"))
	var found_size := sizes.filter(func(size: MapSize) -> bool: return size.id == origin.get("size"))
	if found_biome.is_empty() or found_size.is_empty():
		return null
	var island := EndlessIsland.new(found_biome[0], found_size[0], origin["seed"], waves)
	var data := HexMapData.new()
	data.width = origin["width"]
	data.height = origin["height"]
	data.levels = origin["levels"]
	data.features = origin["features"]
	data.regions = origin["regions"]
	island.map_data = data
	return island if IslandSave.saved_wave(island) >= 0 else null
