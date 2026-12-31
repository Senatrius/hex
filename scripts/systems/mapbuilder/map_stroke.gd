@tool
class_name MapStroke
extends MapEdit

var data: HexMapData
var levels_before := {}
var levels_after := {}
var features_before := {}
var features_after := {}
var regions_before := {}
var regions_after := {}


func _init(p_data: HexMapData) -> void:
	data = p_data


func undo() -> void:
	data.set_levels(levels_before)
	data.set_features(features_before)
	data.set_regions(regions_before)


func redo() -> void:
	data.set_levels(levels_after)
	data.set_features(features_after)
	data.set_regions(regions_after)


func is_empty() -> bool:
	return levels_after.is_empty() and features_after.is_empty() and regions_after.is_empty()


func close() -> void:
	_close(levels_before, levels_after, data.levels)
	_close(features_before, features_after, data.features)
	_close(regions_before, regions_after, data.regions)


static func _close(before: Dictionary, after: Dictionary, now: PackedByteArray) -> void:
	for index: int in before.keys():
		if now[index] == before[index]:
			before.erase(index)
		else:
			after[index] = now[index]
