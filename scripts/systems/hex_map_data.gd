@tool
class_name HexMapData
extends Resource
## A hand-made map: the level of every hex, stored by offset coordinates
## (column and row, like the grid's layout; HexGrid.offset_to_axial converts).
## Level 0 is water. Painted in the editor with the Hex Map Painter plugin.
## Later layers (forests, rocks, rivers...) can sit beside `levels`.

## Emitted when cells change, with their indices into `levels`.
signal cells_changed(indices: PackedInt32Array)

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

var _width := 64
var _height := 64


func _init() -> void:
	levels.resize(_width * _height)


func index_of(column: int, row: int) -> int:
	return row * width + column


func has_cell(column: int, row: int) -> bool:
	return column >= 0 and column < width and row >= 0 and row < height


func get_level(column: int, row: int) -> int:
	return levels[index_of(column, row)] if has_cell(column, row) else -1


## Sets cells by index ({index: level}) and tells listeners which changed.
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


## A map sampled from a greyscale image the way heightmaps always were: each
## cell takes the pixel at its spot, black = 0 (water), white = level_count.
static func from_image(image: Image, columns: int, rows: int, level_count: int) -> HexMapData:
	var data := HexMapData.new()
	data.width = columns
	data.height = rows
	var image_width := image.get_width()
	var image_height := image.get_height()
	for row in rows:
		for column in columns:
			var u := float(column) / float(maxi(columns - 1, 1))
			var v := float(row) / float(maxi(rows - 1, 1))
			var pixel := image.get_pixel(roundi(u * float(image_width - 1)),
					roundi(v * float(image_height - 1)))
			data.levels[data.index_of(column, row)] = clampi(
					roundi(pixel.r * level_count), 0, level_count)
	return data


func _resize(new_width: int, new_height: int) -> void:
	new_width = maxi(new_width, 1)
	new_height = maxi(new_height, 1)
	if new_width == _width and new_height == _height \
			and levels.size() == new_width * new_height:
		return
	var resized := PackedByteArray()
	resized.resize(new_width * new_height)
	if levels.size() == _width * _height:
		for row in mini(_height, new_height):
			for column in mini(_width, new_width):
				resized[row * new_width + column] = levels[index_of(column, row)]
	_width = new_width
	_height = new_height
	levels = resized
	emit_changed()
