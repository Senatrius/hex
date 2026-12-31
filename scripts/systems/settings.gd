class_name Settings

const PATH := "user://settings.cfg"

static var _file: ConfigFile


static func flashes() -> bool:
	return _read().get_value("look", "flashes", true)


static func set_flashes(on: bool) -> void:
	_read().set_value("look", "flashes", on)
	_file.save(PATH)


static func health_bars() -> bool:
	return _read().get_value("look", "health_bars", true)


static func set_health_bars(on: bool) -> void:
	_read().set_value("look", "health_bars", on)
	_file.save(PATH)


static func damage_numbers() -> bool:
	return _read().get_value("look", "damage_numbers", true)


static func set_damage_numbers(on: bool) -> void:
	_read().set_value("look", "damage_numbers", on)
	_file.save(PATH)


static func difficulty() -> StringName:
	return _read().get_value("game", "difficulty", GameBalance.NORMAL)


static func set_difficulty(id: StringName) -> void:
	_read().set_value("game", "difficulty", id)
	_file.save(PATH)


static func tries_everything() -> bool:
	return OS.is_debug_build() and _read().get_value("debug", "try_everything", false)


static func set_tries_everything(on: bool) -> void:
	_read().set_value("debug", "try_everything", on)
	_file.save(PATH)


static func _read() -> ConfigFile:
	if _file == null:
		_file = ConfigFile.new()
		_file.load(PATH)
	return _file
