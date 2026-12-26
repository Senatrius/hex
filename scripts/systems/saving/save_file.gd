class_name SaveFile
## Reads and writes save files: plain values (numbers, strings, vectors,
## arrays, dictionaries), never objects, so a file can't bring in code.


## Writes `data` to `path`. It goes to a file beside it first and then takes
## its place, so a crash half-way leaves the old one whole.
static func write(path: String, data: Dictionary) -> Error:
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		var made := DirAccess.make_dir_recursive_absolute(folder)
		if made != OK:
			return made
	var beside := path + ".new"
	var file := FileAccess.open(beside, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_var(data)
	file.close()
	if not stored:
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(beside, path)


## What `path` holds; empty if there is no such file or it can't be read.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() == 0:
		return {}
	var data: Variant = file.get_var()
	return data if data is Dictionary else {}


static func erase(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## The files `resources` come from, which is how a save names them.
static func paths_of(resources: Array) -> PackedStringArray:
	var paths: PackedStringArray = []
	for resource: Resource in resources:
		paths.append(resource.resource_path)
	return paths
