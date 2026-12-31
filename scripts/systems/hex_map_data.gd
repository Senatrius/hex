@tool
class_name HexMapData
extends Resource

signal cells_changed(indices: PackedInt32Array)
signal features_changed(indices: PackedInt32Array)
signal regions_changed(indices: PackedInt32Array)

## Columns. Changing it keeps what is painted, anchored at column 0.
@export_range(1, 1024) var width: int = 64:
	get:
		return _width
	set(value):
		_resize(value, _height)
## Rows. Changing it keeps what is painted, anchored at row 0.
@export_range(1, 1024) var height: int = 64:
	get:
		return _height
	set(value):
		_resize(_width, value)
## One level per cell, row by row: index = row * width + column. Declared after
## width and height so it loads after them.
@export_storage var levels: PackedByteArray = PackedByteArray()
## One feature per cell, laid out like `levels`: 0 for none, otherwise the
## MapGenerator's features[value - 1].
@export_storage var features: PackedByteArray = PackedByteArray()
@export_storage var regions: PackedByteArray = PackedByteArray()

var _width := 64
var _height := 64

func _init() -> void:
	levels.resize(_width * _height)
	features.resize(_width * _height)
	regions.resize(_width * _height)

func fingerprint() -> int:
	return hash([_width, _height, levels, features, regions])

func index_of(column: int, row: int) -> int:
	return row * width + column

func has_cell(column: int, row: int) -> bool:
	return column >= 0 and column < width and row >= 0 and row < height

func get_level(column: int, row: int) -> int:
	return levels[index_of(column, row)] if has_cell(column, row) else -1

func get_feature(column: int, row: int) -> int:
	if not has_cell(column, row) or features.size() != levels.size():
		return 0
	return features[index_of(column, row)]

func get_region(column: int, row: int) -> int:
	if not has_cell(column, row) or regions.size() != levels.size():
		return 0
	return regions[index_of(column, row)]

func set_features(changes: Dictionary) -> void:
	if features.size() != levels.size():
		features.resize(levels.size())
	var changed := PackedInt32Array()
	for index: int in changes:
		var feature: int = changes[index]
		if features[index] != feature:
			features[index] = feature
			changed.append(index)
	if not changed.is_empty():
		features_changed.emit(changed)
		emit_changed()

func set_regions(changes: Dictionary) -> void:
	if regions.size() != levels.size():
		regions.resize(levels.size())
	var changed := PackedInt32Array()
	for index: int in changes:
		var region: int = changes[index]
		if regions[index] != region:
			regions[index] = region
			changed.append(index)
	if not changed.is_empty():
		regions_changed.emit(changed)
		emit_changed()

func set_levels(changes: Dictionary) -> void:
	var changed := PackedInt32Array()
	for index: int in changes:
		var level: int = changes[index]
		if levels[index] != level:
			levels[index] = level
			changed.append(index)
	if not changed.is_empty():
		cells_changed.emit(changed)
		emit_changed()


func copy() -> HexMapData:
	var other := HexMapData.new()
	other.become(self)
	return other


func become(other: HexMapData) -> void:
	width = other.width
	height = other.height
	levels = other.levels.duplicate()
	features = other.features.duplicate()
	regions = other.regions.duplicate()


func _resize(new_width: int, new_height: int) -> void:
	new_width = maxi(new_width, 1)
	new_height = maxi(new_height, 1)
	if new_width == _width and new_height == _height \
			and levels.size() == new_width * new_height:
		return
	levels = _resized(levels, new_width, new_height)
	features = _resized(features, new_width, new_height)
	regions = _resized(regions, new_width, new_height)
	_width = new_width
	_height = new_height
	emit_changed()


func _resized(cells: PackedByteArray, new_width: int, new_height: int) -> PackedByteArray:
	var resized := PackedByteArray()
	resized.resize(new_width * new_height)
	if cells.size() == _width * _height:
		for row in mini(_height, new_height):
			for column in mini(_width, new_width):
				resized[row * new_width + column] = cells[index_of(column, row)]
	return resized
