class_name Surveyor
extends RewardEffect

@export var piece: RoadPiece


func _ready() -> void:
	var pieces := system.road_builder().hand.pieces
	if not pieces.has(piece):
		pieces.append(piece)


func stop() -> void:
	system.road_builder().hand.pieces.erase(piece)
