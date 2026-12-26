class_name EndlessIsland
extends Island
## An island made for one endless game. It isn't a file: its save holds the
## map itself, so a game goes on as it was even after a newer version of the
## game would make another map from the same seed.

## One endless game is kept at a time, so they all have the same id.
const ID := &"endless"

var biome: Biome
var map_size: MapSize
## What the player typed or was given: a number or a word.
var map_seed: String


func _init(p_biome: Biome = null, p_size: MapSize = null, p_seed := "", p_waves: WaveProfile = null) -> void:
	if p_biome == null:
		return
	biome = p_biome
	map_size = p_size
	map_seed = p_seed
	id = ID
	display_name = "%s %s" % [biome.display_name, map_seed]
	top_level = biome.top_level
	look = biome.look
	has_smoke = biome.has_smoke
	event = biome.event
	buildings = biome.buildings
	# The same map always has the same waves, another one others.
	waves = p_waves.duplicate()
	waves.wave_seed = hash([biome.id, map_seed])


func is_endless() -> bool:
	return true


## Everything needed to put it together again.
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
