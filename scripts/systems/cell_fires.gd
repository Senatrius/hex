class_name CellFires
extends RefCounted

var parent: Node
var fire_scene: PackedScene
var _fires: Dictionary[Vector2i, GroundFire] = {}


func _init(p_parent: Node, p_fire_scene: PackedScene) -> void:
	parent = p_parent
	fire_scene = p_fire_scene


func light(hex: Vector2i, at: Vector3, cell_length: float, seconds: float,
		damage_per_second: float, source: TowerTally = null) -> bool:
	var fire := _fire_at(hex)
	if fire != null:
		fire.rekindle()
		return false
	fire = fire_scene.instantiate() as GroundFire
	fire.cell_length = cell_length
	fire.duration = seconds
	fire.damage_per_second = damage_per_second
	fire.source = source
	parent.add_child(fire)
	fire.global_position = at
	_fires[hex] = fire
	fire.tree_exiting.connect(_forget.bind(hex, fire))
	return true


func is_burning(hex: Vector2i) -> bool:
	return _fire_at(hex) != null


func any() -> bool:
	for hex in _fires:
		if _fire_at(hex) != null:
			return true
	return false


func cells() -> Array[Vector2i]:
	var burning: Array[Vector2i] = []
	for hex in _fires:
		if _fire_at(hex) != null:
			burning.append(hex)
	return burning


func put_out() -> void:
	for fire in _fires.values():
		fire.set_physics_process(false)
		fire.queue_free()
	_fires.clear()


func _fire_at(hex: Vector2i) -> GroundFire:
	var fire: GroundFire = _fires.get(hex)
	if fire == null or fire.is_queued_for_deletion():
		return null
	return fire


func _forget(hex: Vector2i, fire: GroundFire) -> void:
	if _fires.get(hex) == fire:
		_fires.erase(hex)
