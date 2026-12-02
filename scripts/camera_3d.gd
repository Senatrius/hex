extends Camera3D

const RAY_LENGTH: int = 1000
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == 1:
		var space_state = get_world_3d().direct_space_state
		var mouse_position = get_viewport().get_mouse_position()

		var origin = project_ray_origin(mouse_position)
		var end = origin + project_ray_normal(mouse_position) * RAY_LENGTH
		var query = PhysicsRayQueryParameters3D.create(origin, end)
		query.collide_with_areas = true

		var result = space_state.intersect_ray(query)

		print(result)
