class_name Fireball
extends JoinedCombo

## Damage per second of the burning road, as a share of the flamethrower's.
@export_range(0.0, 2.0, 0.05) var road_heat: float = 0.5
@export var burn_seconds: float = 3.0
## The burning road.
@export var fire_scene: PackedScene = preload("res://scenes/ground_fire.tscn")
## Copied onto every boulder.
@export var flame: CPUParticles3D

var _fires: CellFires
var _boulders: Dictionary[RollingBoulder, Vector2i] = {}


func _ready() -> void:
	super()
	_fires = CellFires.new(self, fire_scene)
	(weapon as RollerTower).rolled.connect(_on_rolled)


func changes() -> Array[StatChange]:
	return [change(&"roll_cells", StatChange.Op.ADD, helper.extra_reach)]


func facts() -> Array[PackedStringArray]:
	return [
		["Road burns for", "%s s" % ChargedCombo._short(burn_seconds)],
		["At", "%d damage per second" % roundi(_heat())],
	]


func _heat() -> float:
	return (helper as FlameTower).flame_dps() * road_heat


func _on_rolled(boulder: RollingBoulder) -> void:
	_boulders[boulder] = HexGrid.NO_HEX
	boulder.tree_exiting.connect(_forget.bind(boulder))
	var burning := flame.duplicate() as CPUParticles3D
	boulder.add_child(burning)
	burning.scale_amount_min = 0.6 * weapon.cell_length
	burning.scale_amount_max = 1.0 * weapon.cell_length
	burning.initial_velocity_max = 0.8 * weapon.cell_length
	burning.emitting = true


func _forget(boulder: RollingBoulder) -> void:
	_boulders.erase(boulder)


func _physics_process(_delta: float) -> void:
	for boulder in _boulders:
		var hex := weapon.grid.world_to_axial(weapon.map_transform.affine_inverse() * boulder.global_position)
		var spot := weapon.road.get_cell(hex)
		if hex != _boulders[boulder] and spot != null:
			_boulders[boulder] = hex
			_fires.light(hex, weapon.road_cell_position(spot), weapon.cell_length, burn_seconds, _heat(),
					helper.tally)


func _release(roller: Tower) -> void:
	if (roller as RollerTower).rolled.is_connected(_on_rolled):
		(roller as RollerTower).rolled.disconnect(_on_rolled)
