class_name SaveFile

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


static func paths_of(resources: Array) -> PackedStringArray:
	var paths: PackedStringArray = []
	for resource: Resource in resources:
		paths.append(resource.resource_path)
	return paths
