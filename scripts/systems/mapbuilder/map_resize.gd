class_name MapResize
extends MapEdit
## Another width and height for a map. What is painted keeps its place against
## one side, corner or the middle of the map; what no longer fits is cut off.

## How far everything painted moves, in columns and rows.
var shift := Vector2i.ZERO

var _data: HexMapData
var _before: HexMapData
var _after: HexMapData


## `keep` is what stays where it is: -1 the left or top side, 0 the middle, 1
## the right or bottom side.
func _init(data: HexMapData, width: int, height: int, keep: Vector2i) -> void:
	_data = data
	_before = data.copy()
	var more := Vector2i(width - data.width, height - data.height)
	shift = Vector2i(more.x * (keep.x + 1) / 2.0, more.y * (keep.y + 1) / 2.0)
	# Every other row is set half a hex to the side, so by an odd number of rows
	# everything would change shape.
	if shift.y % 2 != 0:
		shift.y -= signi(shift.y)
	_after = HexMapData.new()
	_after.width = width
	_after.height = height
	for row in height:
		for column in width:
			var from := Vector2i(column, row) - shift
			if not data.has_cell(from.x, from.y):
				continue
			var index := _after.index_of(column, row)
			_after.levels[index] = data.get_level(from.x, from.y)
			_after.features[index] = data.get_feature(from.x, from.y)
			_after.regions[index] = data.get_region(from.x, from.y)


func undo() -> void:
	_data.become(_before)


func redo() -> void:
	_data.become(_after)


## How many hexes of land it cuts off.
func lost_land() -> int:
	return _land(_before) - _land(_after)


static func _land(data: HexMapData) -> int:
	return data.levels.size() - data.levels.count(0)
