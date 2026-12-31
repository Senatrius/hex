class_name Coating
extends RefCounted

const HOLD_SECONDS := 0.3

var liquid: Liquid
var spray: Spray
var amount := 0.0

var _body: Node3D
var _meshes: Array[GeometryInstance3D] = []
var _hold_left := 0.0
var _wear := 0.0
var _stopped_left := 0.0
var _shown_overlay: Material
var _stop_look: MeshInstance3D


func _init(body: Node3D, meshes: Array[GeometryInstance3D]) -> void:
	_body = body
	_meshes = meshes


func add(p_spray: Spray, share: float) -> bool:
	if not can_take(p_spray.liquid):
		return false
	if liquid != p_spray.liquid:
		clear()
	liquid = p_spray.liquid
	spray = p_spray
	_hold_left = HOLD_SECONDS
	if is_stopping():
		return false
	var covered := amount < 1.0 and amount + share >= 1.0
	amount = minf(amount + share, 1.0)
	_wear = amount / maxf(spray.wear_seconds, 0.05)
	if covered and liquid.stop_seconds > 0.0:
		_stopped_left = liquid.stop_seconds + spray.stop_extra
		_show_stop(true)
	_show()
	return covered


func tick(delta: float) -> void:
	if liquid == null:
		return
	if _stopped_left > 0.0:
		_stopped_left -= delta
		if _stopped_left > 0.0:
			return
		amount = liquid.left_after_stop
		_show_stop(false)
	_hold_left -= delta
	if _hold_left <= 0.0:
		amount -= delta * _wear
		if amount <= 0.0:
			clear()
			return
	_show()


func clear() -> void:
	liquid = null
	spray = null
	amount = 0.0
	_stopped_left = 0.0
	_show_stop(false)
	_show()


func is_stopping() -> bool:
	return _stopped_left > 0.0


func speed_factor() -> float:
	return 0.0 if is_stopping() else walking_factor()


func walking_factor() -> float:
	return lerpf(1.0, liquid.speed_factor, amount) if liquid != null else 1.0


func stop_left() -> float:
	return maxf(_stopped_left, 0.0)


func shorten_stop(seconds: float) -> void:
	_stopped_left = seconds
	if _stopped_left <= 0.0:
		_show_stop(false)


func damage_factor(type: Damage.Type) -> float:
	if liquid == null or type != Damage.Type.CRUSH:
		return 1.0
	return lerpf(1.0, liquid.crush_factor, amount)


func armour_factor() -> float:
	return lerpf(1.0, liquid.armour_factor, amount) if liquid != null else 1.0


func corrosion() -> float:
	return spray.burn_dps * liquid.corrosion * amount if liquid != null else 0.0


func can_take(other: Liquid) -> bool:
	return liquid == null or liquid == other or liquid.washes_off


func burns() -> bool:
	return liquid != null and liquid.burn_seconds > 0.0


func lightning_leap() -> float:
	return liquid.lightning_leap if liquid != null else 0.0


func conducts() -> bool:
	return liquid != null and liquid.conducts


func _show() -> void:
	var overlay: Material = liquid.overlay(amount) if liquid != null else null
	if overlay == _shown_overlay:
		return
	_shown_overlay = overlay
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = overlay


func _show_stop(on: bool) -> void:
	if not on:
		if is_instance_valid(_stop_look):
			_stop_look.queue_free()
		_stop_look = null
	elif liquid.stop_mesh != null and _stop_look == null:
		_stop_look = MeshInstance3D.new()
		_stop_look.name = "Stopped"
		_stop_look.mesh = liquid.stop_mesh
		_stop_look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(_stop_look)
