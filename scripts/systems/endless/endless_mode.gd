class_name EndlessMode
extends Resource

@export var biomes: Array[Biome] = []
@export var sizes: Array[MapSize] = []
## Its wave_seed is set from the map's.
@export var waves: WaveProfile


func make_island(biome: Biome, size: MapSize, map_seed: String) -> EndlessIsland:
	var island := EndlessIsland.new(biome, size, map_seed, waves)
	island.map_data = MapMaker.make(biome.recipe, size.hexes, size.capitals, hash([biome.id, map_seed]))
	return island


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
