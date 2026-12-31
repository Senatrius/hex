class_name Rockfall
extends StrikeEvent

const FALL_SECONDS := 0.55
const LIES_SECONDS := 1.6

@export_category("Look")
@export var rock: Mesh
## How big a rock is, and how high it comes from, in cells.
@export_range(0.1, 2.0, 0.05) var rock_size: float = 0.65
@export var fall_height: float = 7.0
@export var dust: PackedScene


func _ready() -> void:
	events.tower_builder.add_note_source(&"rockfall", note_for)


func note_for(_tower: Tower, _hex: Vector2i) -> String:
	if not is_on and not events.is_coming():
		return ""
	return "%s: rocks can knock it out here." % ("Rockfall" if is_on else "Rockfall next wave")


func strike(hex: Vector2i) -> void:
	var stone := MeshInstance3D.new()
	stone.mesh = rock
	stone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(stone)
	var ground := _top_of(hex)
	var turn := Basis.from_euler(Vector3(_dice.randf(), _dice.randf(), _dice.randf()) * TAU)
	stone.global_transform = Transform3D(turn.scaled(Vector3.ONE * rock_size * _cell()),
			ground + Vector3.UP * fall_height * _cell())
	var tween := stone.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(stone, "global_position", ground + Vector3.UP * rock_size * _cell() * 0.3, FALL_SECONDS) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_land.bind(hex, ground))
	tween.tween_interval(LIES_SECONDS)
	tween.tween_property(stone, "scale", Vector3.ONE * 0.01, 0.4)
	tween.tween_callback(stone.queue_free)


func _land(hex: Vector2i, ground: Vector3) -> void:
	_hit(hex)
	var puff := dust.instantiate() as Impact
	puff.radius = hit_cells * _cell()
	puff.color = Color(0.62, 0.56, 0.50)
	puff.duration = 0.5
	add_child(puff)
	puff.global_position = ground
