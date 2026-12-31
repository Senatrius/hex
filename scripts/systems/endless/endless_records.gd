class_name EndlessRecords

const PATH := "user://endless.save"
const VERSION := 1

static var _best: Dictionary = {}
static var _loaded := false


static func best_wave(biome: Biome, size: MapSize) -> int:
	_load()
	return _best.get(_key(biome, size), 0)


static func report(island: EndlessIsland, wave: int) -> bool:
	if wave <= best_wave(island.biome, island.map_size):
		return false
	_best[_key(island.biome, island.map_size)] = wave
	var error := SaveFile.write(PATH, {"version": VERSION, "best": _best})
	if error != OK:
		push_error("The records couldn't be saved: %s" % error_string(error))
	return true


static func _key(biome: Biome, size: MapSize) -> String:
	return "%s/%s" % [biome.id, size.id]


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data := SaveFile.read(PATH)
	if data.get("version") == VERSION:
		_best = data["best"]
