class_name Surveyor
extends RewardEffect
## Shuffles another kind of road piece into the cards.

@export var piece: RoadPiece


func _ready() -> void:
	system.road_builder().add_piece(piece)


func stop() -> void:
	system.road_builder().remove_piece(piece)
