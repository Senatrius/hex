class_name SprayerTower
extends Tower
## Sprayer: doesn't hurt anyone. It showers everyone round it with a liquid
## that sticks (see Liquid and Coating), changing how they move and what other
## towers do to them. Water at first; an upgrade picks what else to spray.

@export var liquid: Liquid
## How fast it covers enemies, as a multiple of the liquid's own rate.
@export var flow: float = 1.0
## Seconds it takes to wear off an enemy that is out of the spray.
@export var wear_seconds: float = 3.0
## Damage per second of its liquid's fire, if that burns.
@export var burn_dps: float = 2.5

@export_group("Look")
## The jets, all turning together. Their speed is set so drops come down in
## its cells.
@export var jets: Array[CPUParticles3D] = []
## Turns per second.
@export var spin: float = 0.45
## Seconds the spray keeps going after the last enemy.
@export var spray_linger: float = 0.6
## Drop size, in cells (the particle mesh should be 1 unit across).
@export var drop_cells: float = 0.016
## Puddle radius, as a share of a hex's size, and how solid puddles look.
@export_range(0.3, 1.0, 0.05) var puddle_size: float = 0.8
@export_range(0.0, 1.0, 0.05) var puddle_opacity: float = 0.22
@export_group("")

var _spray_left := 0.0
var _puddles: MultiMeshInstance3D


func _init() -> void:
	damage_type = Damage.Type.NONE
	# It falls on the road: fliers pass over it.
	hits_fliers = false


## It doesn't pick targets.
func chooses_targets() -> bool:
	return false


func _ready() -> void:
	super()
	for jet in jets:
		jet.emitting = false
	_update_look()


func _targets_changed() -> void:
	if is_inside_tree():
		_update_look()


func _process(delta: float) -> void:
	super(delta)
	_spray_left = maxf(_spray_left - delta, 0.0)
	for jet in jets:
		jet.emitting = _spray_left > 0.0 and not dormant
		if jet.emitting:
			jet.rotate_y(TAU * spin * delta)


func _attack() -> bool:
	var under := enemies_in_range()
	for enemy in under:
		enemy.coat(liquid, fire_interval, flow, wear_seconds, burn_dps)
	if under.is_empty():
		return false
	_spray_left = spray_linger
	return true


## Sets the spray's colour and reach, and the puddles.
func _update_look() -> void:
	if liquid == null or grid == null:
		return
	var reach := reach_pattern().reach + 0.35
	for jet in jets:
		# From the top of the tower to the ground `reach` cells out.
		var time := jet.lifetime
		var out := reach * cell_length / time
		var fall := jet.gravity.length()
		var up := fall * time * 0.5 - (jet.global_position.y - global_position.y) / time
		jet.direction = Vector3(0.0, up, -out).normalized()
		jet.initial_velocity_max = Vector2(out, up).length()
		jet.initial_velocity_min = jet.initial_velocity_max * 0.45
		jet.scale_amount_min = drop_cells * cell_length
		jet.scale_amount_max = drop_cells * cell_length * 2.0
		jet.color = liquid.color
	_draw_puddles()


## A flat, see-through patch on every cell it covers.
func _draw_puddles() -> void:
	if _puddles != null:
		_puddles.free()
		_puddles = null
	if puddle_opacity <= 0.0:
		return
	var size := grid.hex_size
	var patch := CylinderMesh.new()
	patch.top_radius = puddle_size * size
	patch.bottom_radius = puddle_size * size
	patch.height = 0.02 * size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(liquid.color, puddle_opacity)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.15
	patch.material = material
	var cells: Array[Vector2i] = []
	for hex in target_cells():
		if grid.has_hex(hex) and grid.get_height(hex) > 0:
			cells.append(hex)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = cells.size()
	for i in cells.size():
		# Just above the road, so it shows there too.
		var spot := cell_position(cells[i], true) + map_transform.basis.y.normalized() * 0.05 * size
		# A little turned per cell, so the patches don't look stamped.
		var turn := Basis(Vector3.UP, 0.15 * sin(cells[i].x * 1.7 + cells[i].y * 2.3))
		multimesh.set_instance_transform(i, Transform3D(map_transform.basis * turn, spot))
	_puddles = MultiMeshInstance3D.new()
	_puddles.name = "Puddles"
	_puddles.top_level = true
	_puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puddles.multimesh = multimesh
	add_child(_puddles)
	_puddles.global_transform = Transform3D.IDENTITY


func stat_summary() -> String:
	var text := "%s: %s, covers in %s s" % [liquid.display_name, liquid.summary(),
			_short(liquid.fill_seconds / flow)]
	if liquid.burn_seconds > 0.0:
		text += ", burns for %s damage per second" % _short(burn_dps)
	return text
