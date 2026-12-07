class_name GreekFire
extends ComboEffect
## Pontoon + flamethrower: the pontoon spreads oil on the water in its reach
## (drawn as a dark slick). Whenever the flamethrower fires, at anything, the
## whole slick burns for `burn_seconds`, and enemies on it (on bridges) catch
## fire and keep burning after they leave (see Enemy.ignite()). Bridges become
## fire traps, and the harpoon drags enemies back into the flames.

@export var burn_seconds: float = 4.0
## Damage per second of the burning water itself.
@export var damage_per_second: float = 3.0
## What enemies on the burning slick catch.
@export var ignite_dps: float = 2.0
@export var ignite_seconds: float = 2.0
## The burning water (a GroundFire scene), one per cell.
@export var fire_scene: PackedScene
@export var oil_color: Color = Color(0.08, 0.07, 0.06, 0.55)

## The water cells with oil on them.
var slick: Array[Vector2i] = []

var _pontoon: PontoonTower
var _flame: FlameTower
var _fires: CellFires
var _oil: MultiMeshInstance3D


func _ready() -> void:
	_pontoon = formation.member(PontoonTower) as PontoonTower
	_flame = formation.member(FlameTower) as FlameTower
	var grid := _pontoon.grid
	for hex in _pontoon.target_cells():
		if grid.has_hex(hex) and grid.get_height(hex) == 0:
			slick.append(hex)
	_draw_oil()
	_fires = CellFires.new(self, fire_scene)
	_flame.fired.connect(_on_flame)


func _process(_delta: float) -> void:
	if not _fires.any():
		return
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and not enemy.flying \
				and _fires.is_burning(enemy.cell):
			enemy.ignite(ignite_dps, ignite_seconds)


func is_burning() -> bool:
	return _fires != null and _fires.any()


func _on_flame() -> void:
	var lit := false
	var up := _pontoon.map_transform.basis.y.normalized()
	var road := _pontoon.road
	for hex in slick:
		# The burning oil reaches up to a bridge over it: the fire is on the deck
		# there, so it burns whoever is crossing.
		var deck := road.get_deck(hex) if road != null else null
		var at := _pontoon.road_cell_position(deck) if deck != null else _pontoon.cell_position(hex, true)
		if _fires.light(hex, at + up * 0.02 * _pontoon.grid.hex_size,
				_pontoon.cell_length, burn_seconds, damage_per_second):
			lit = true
	if lit:
		triggered.emit()


## The slick: a dark, see-through patch on each oily water cell, just above
## the water.
func _draw_oil() -> void:
	var grid := _pontoon.grid
	var size := grid.hex_size
	var patch := CylinderMesh.new()
	patch.top_radius = 0.85 * size
	patch.bottom_radius = 0.85 * size
	patch.height = 0.01 * size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = oil_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.1
	material.metallic = 0.3
	patch.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = slick.size()
	var up := _pontoon.map_transform.basis.y.normalized()
	for i in slick.size():
		# Bridge decks sit 0.08 hex above the water; the oil just above the water.
		var spot := _pontoon.cell_position(slick[i], true) - up * 0.06 * size
		multimesh.set_instance_transform(i, Transform3D(_pontoon.map_transform.basis, spot))
	_oil = MultiMeshInstance3D.new()
	_oil.name = "Oil"
	_oil.top_level = true
	_oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_oil.multimesh = multimesh
	add_child(_oil)
	_oil.global_transform = Transform3D.IDENTITY


func _stop() -> void:
	if is_instance_valid(_flame) and _flame.fired.is_connected(_on_flame):
		_flame.fired.disconnect(_on_flame)
	if _fires != null:
		_fires.put_out()
	if _oil != null:
		_oil.visible = false
	set_process(false)
