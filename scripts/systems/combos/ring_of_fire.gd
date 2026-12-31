class_name RingOfFire
extends JoinedCombo

## Hexes round the sprayer the flames reach. The flamethrower's own extra
## reach comes on top.
@export var reach: int = 2
## What the flamethrower's damage is multiplied by.
@export var damage_factor: float = 0.6
## How fast the flames cover enemies in the sprayer's liquid, as a share of
## what lies on the road would.
@export_range(0.0, 1.0, 0.05) var covering: float = 0.5
@export_group("Look")
@export_range(3, 12) var flames: int = 6
## Turns per second.
@export var spin: float = 0.35

var _flames: Node3D


func _ready() -> void:
	super()
	weapon.lend_cells(_cells)
	weapon.fired.connect(_on_fired)
	var burner := (weapon as FlameTower).flame
	burner.visible = false
	_flames = Node3D.new()
	add_child(_flames)
	_flames.global_position = helper.muzzle_position()
	for i in flames:
		var flame := burner.duplicate() as CPUParticles3D
		flame.visible = true
		flame.amount *= 2
		flame.emitting = false
		_flames.add_child(flame)
		flame.transform = Transform3D(Basis(Vector3.UP, TAU * i / flames), Vector3.ZERO)
	_change_weapon()


func _change_weapon() -> void:
	super()
	if _flames == null:
		return
	for flame: CPUParticles3D in _flames.get_children():
		flame.initial_velocity_min = (_reach() + 0.4) * weapon.cell_length / flame.lifetime
		flame.initial_velocity_max = flame.initial_velocity_min * 1.15
		flame.scale_amount_min = 0.5 * weapon.cell_length
		flame.scale_amount_max = 0.85 * weapon.cell_length


func changes() -> Array[StatChange]:
	return [change(&"damage", StatChange.Op.MULTIPLY, damage_factor)]


func facts() -> Array[PackedStringArray]:
	return [
		["Burns", "%d hexes all round" % _reach()],
		["Damage", percent(damage_factor)],
		["Covers in", (helper as SprayerTower).liquid.display_name.to_lower()],
	]


func _reach() -> int:
	return maxi(reach + weapon.extra_reach, 1)


func _cells() -> Array[Vector2i]:
	return HexGrid.within(helper.cell, _reach())


func _on_fired() -> void:
	var sprayer := helper as SprayerTower
	var share := weapon.fire_interval * sprayer.flow / sprayer.liquid.fill_seconds * covering
	for enemy in weapon.enemies_in_range():
		if sprayer.hits_fliers or not enemy.flying:
			sprayer.douse(enemy, share)


func _physics_process(delta: float) -> void:
	_flames.rotate_y(TAU * spin * delta)
	for flame: CPUParticles3D in _flames.get_children():
		flame.emitting = (weapon as FlameTower).is_burning()


func _release(flamethrower: Tower) -> void:
	if flamethrower.fired.is_connected(_on_fired):
		flamethrower.fired.disconnect(_on_fired)
		(flamethrower as FlameTower).flame.visible = true
		flamethrower.lend_cells(Callable())
