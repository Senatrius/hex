class_name SalvageCrew
extends RewardEffect
## Free tear-backs every break (see RoadBuilder.free_tear_backs), starting with
## the current one.

@export_range(1, 5) var free_tear_backs: int = 1


func _ready() -> void:
	system.road_builder().add_free_tear_backs(free_tear_backs)


func stop() -> void:
	system.road_builder().add_free_tear_backs(-free_tear_backs)
