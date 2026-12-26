class_name Grove
extends Landmark
## Every few seconds roots come up and hold a random enemy or two in place.

@export var every: float = 4.0
@export_range(1, 10) var targets: int = 2
@export var hold_seconds: float = 2.0
## What holds them, for as long as it does, and its size in cells.
@export var roots: PackedScene = preload("res://scenes/landmarks/roots.tscn")
@export var roots_size: float = 0.5

var _wait := 0.0


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if _wait > 0.0 or not awake:
		return
	# Not those already held: that would do nothing.
	var free := passing().filter(func(enemy: Enemy) -> bool: return not enemy.is_held())
	if free.is_empty():
		return
	_wait = every
	free.shuffle()
	for enemy: Enemy in free.slice(0, targets):
		enemy.slow(0.0, hold_seconds)
		_grow_round(enemy)


func _grow_round(enemy: Enemy) -> void:
	var grown := roots.instantiate() as Node3D
	system.add_child(grown)
	var size := roots_size * cell_length()
	grown.global_position = enemy.global_position
	grown.rotation.y = randf() * TAU
	grown.scale = Vector3(size, 0.01, size)
	var tween := grown.create_tween()
	tween.tween_property(grown, "scale:y", size, 0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(hold_seconds - 0.4, 0.0))
	tween.tween_property(grown, "scale:y", 0.01, 0.2)
	tween.tween_callback(grown.queue_free)
