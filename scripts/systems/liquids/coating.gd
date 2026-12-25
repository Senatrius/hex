class_name Coating
extends RefCounted
## The liquid on one enemy: how covered it is, whether that has stopped it, and
## how it looks. It builds up under the spray and wears off after it. The enemy
## asks it for its effects (see Enemy.coat()).

## Seconds after the last spray before it starts to wear off.
const HOLD_SECONDS := 0.3

## What is on it, or null, and the spray it came from.
var liquid: Liquid
var spray: Spray
## How covered it is, 0 to 1.
var amount := 0.0

## The model the look goes on, and its meshes.
var _body: Node3D
var _meshes: Array[GeometryInstance3D] = []
var _hold_left := 0.0
var _stopped_left := 0.0
var _shown_overlay: Material
var _stop_look: MeshInstance3D


## `meshes` are what gets the colour, `body` is where the look when stopped
## goes.
func _init(body: Node3D, meshes: Array[GeometryInstance3D]) -> void:
	_body = body
	_meshes = meshes


## Adds `share` of a full cover of `p_spray`. Returns whether that is what
## covered it (and stopped it, if its liquid does).
func add(p_spray: Spray, share: float) -> bool:
	if liquid != null and liquid != p_spray.liquid:
		if not liquid.washes_off:
			return false
		clear()
	liquid = p_spray.liquid
	spray = p_spray
	_hold_left = HOLD_SECONDS
	if is_stopping():
		return false
	var covered := amount < 1.0 and amount + share >= 1.0
	amount = minf(amount + share, 1.0)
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
		amount -= delta / maxf(spray.wear_seconds, 0.05)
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


## Whether it has the enemy stopped (rooted, frozen).
func is_stopping() -> bool:
	return _stopped_left > 0.0


## The share of its speed it leaves the enemy.
func speed_factor() -> float:
	return 0.0 if is_stopping() else walking_factor()


## The share of its speed it leaves an enemy that isn't stopped.
func walking_factor() -> float:
	return lerpf(1.0, liquid.speed_factor, amount) if liquid != null else 1.0


## Seconds it still has the enemy stopped for.
func stop_left() -> float:
	return maxf(_stopped_left, 0.0)


## Has it stopped for only `seconds` more.
func shorten_stop(seconds: float) -> void:
	_stopped_left = seconds
	if _stopped_left <= 0.0:
		_show_stop(false)


## What `type` of damage is multiplied by.
func damage_factor(type: Damage.Type) -> float:
	if liquid == null or type != Damage.Type.CRUSH:
		return 1.0
	return lerpf(1.0, liquid.crush_factor, amount)


## Whether fire sets it alight.
func burns() -> bool:
	return liquid != null and liquid.burn_seconds > 0.0


## Cells further lightning can jump to it.
func lightning_leap() -> float:
	return liquid.lightning_leap if liquid != null else 0.0


## Whether lightning reaches it at full strength.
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
