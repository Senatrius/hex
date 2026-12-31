class_name MapDraft
extends RefCounted

const FOLDER := "user://maps"
const EXTENSION := "map"
const VERSION := 1
const EXPORT_FOLDER := "res://resources/maps"
const LEAST_HEXES := 16
const MOST_HEXES := 512

var title := "New map"
var land: StringName
var data: HexMapData
var export_name := ""
var is_changed := false

var _path := ""


static func create(p_title: String, p_land: StringName, p_data: HexMapData) -> MapDraft:
	var draft := MapDraft.new()
	draft.land = p_land
	draft.data = p_data
	draft.title = free_title(p_title)
	draft.export_name = p_title.validate_filename().to_snake_case()
	return draft


static func blank(width: int, height: int) -> HexMapData:
	var data := HexMapData.new()
	data.width = width
	data.height = height
	return data


static func saved_titles() -> PackedStringArray:
	var titles: PackedStringArray = []
	if DirAccess.dir_exists_absolute(FOLDER):
		for file in DirAccess.get_files_at(FOLDER):
			if file.get_extension() == EXTENSION:
				titles.append(file.get_basename())
	titles.sort()
	return titles


static func free_title(wanted: String) -> String:
	var base := wanted.validate_filename().strip_edges()
	if base.is_empty():
		base = "New map"
	var taken := saved_titles()
	var found := base
	var number := 2
	while taken.has(found):
		found = "%s %d" % [base, number]
		number += 1
	return found


static func open(saved_title: String) -> MapDraft:
	var path := _path_for(saved_title)
	var file := SaveFile.read(path)
	if not _is_sound(file):
		return null
	var draft := MapDraft.new()
	draft.title = saved_title
	draft.land = file["land"]
	draft.export_name = file["export_name"]
	draft.data = blank(file["width"], file["height"])
	draft.data.levels = file["levels"]
	draft.data.features = file["features"]
	draft.data.regions = file["regions"]
	draft._path = path
	return draft


static func erase(saved_title: String) -> void:
	SaveFile.erase(_path_for(saved_title))


func rename(wanted: String) -> void:
	if wanted == title:
		return
	title = free_title(wanted)
	is_changed = true


func save() -> Error:
	var path := _path_for(title)
	var error := SaveFile.write(path, {
		"version": VERSION,
		"land": land,
		"export_name": export_name,
		"width": data.width,
		"height": data.height,
		"levels": data.levels,
		"features": data.features,
		"regions": data.regions,
	})
	if error != OK:
		return error
	if not _path.is_empty() and _path != path:
		SaveFile.erase(_path)
	_path = path
	is_changed = false
	return OK


static func can_export() -> bool:
	return OS.has_feature("editor")


func export_path() -> String:
	return "%s/%s.tres" % [EXPORT_FOLDER, export_name]


func export() -> Error:
	var path := export_path()
	var target: HexMapData = load(path) if ResourceLoader.exists(path) else HexMapData.new()
	target.become(data)
	return ResourceSaver.save(target, path)


static func _path_for(any_title: String) -> String:
	return "%s/%s.%s" % [FOLDER, any_title.validate_filename(), EXTENSION]


static func _is_sound(file: Dictionary) -> bool:
	if file.get("version") != VERSION:
		return false
	for key: String in ["width", "height"]:
		if not file.get(key) is int or file[key] < 1 or file[key] > MOST_HEXES:
			return false
	for key: String in ["levels", "features", "regions"]:
		if not file.get(key) is PackedByteArray or file[key].size() != file["width"] * file["height"]:
			return false
	return (file.get("land") is StringName or file.get("land") is String) and file.get("export_name") is String
