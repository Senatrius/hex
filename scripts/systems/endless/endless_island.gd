class_name EndlessIsland
extends Island

const ID := &"endless"

var biome: Biome
var map_size: MapSize
var map_seed: String


func _init(p_biome: Biome = null, p_size: MapSize = null, p_seed := "", p_waves: WaveProfile = null) -> void:
	if p_biome == null:
		return
	biome = p_biome
	map_size = p_size
	map_seed = p_seed
	id = ID
	display_name = "%s %s" % [biome.display_name, map_seed]
	biome.give_to(self)
	waves = p_waves.duplicate()
	waves.wave_seed = hash([biome.id, map_seed])


func is_endless() -> bool:
	return true


func origin() -> Dictionary:
	return {
		"biome": biome.id,
		"size": map_size.id,
		"seed": map_seed,
		"width": map_data.width,
		"height": map_data.height,
		"levels": map_data.levels,
		"features": map_data.features,
		"regions": map_data.regions,
	}
