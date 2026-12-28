class_name RollerTower
extends Tower
## Roller: faces a road cell next to it and, when an enemy is on its stretch
## of road, sends a boulder rolling from that cell along the road, away from
## the camp (towards the enemies), for `roll_cells` cells. It follows bends;
## at a fork it takes the longest branch. Every enemy it rolls over takes
## `damage` once. Rewards long unbranched roads, however they wind. Its target
## cells are the stretch it rolls, and follow the road as it grows.
##
## Slopes matter: downhill a boulder gets further and hits harder the lower it
## has come, uphill the other way round (see RollingBoulder.force_at()).

## How many road cells a boulder rolls on level ground.
@export_range(2, 20) var roll_cells: int = 6
## How much less far a cell takes it for every level it goes down, and more for
## every level up, as a part of a cell.
@export_range(0.0, 1.0, 0.05) var slope_help: float = 0.5
## The rolling boulder (a scene with a RollingBoulder root).
@export var boulder_scene: PackedScene

## Seconds everyone it hits staggers, held in place.
@export var stagger_seconds: float = 0.4

@export_group("Upgrades")
## Cells every enemy hit is knocked back down the road (0 = none).
@export var knockback_cells: float = 0.0
## Speed of enemies hit, as a share of normal, for hit_slow_seconds (1 = no
## slow).
@export_range(0.0, 1.0, 0.05) var hit_slow_factor: float = 1.0
@export var hit_slow_seconds: float = 2.0
## Boulders per roll, one after another.
@export_range(1, 4) var boulders_per_roll: int = 1
## Seconds between boulders of one roll.
@export var boulder_gap: float = 0.5
@export_group("")

## Road size the cached stretch was worked out for (see target_cells()).
var _stretch_key := -1


func _init() -> void:
	# Its kind of damage, unless its scene says otherwise.
	damage_type = Damage.Type.CRUSH
	# On the ground: fliers pass over it.
	hits_fliers = false


## It doesn't pick targets.
func chooses_targets() -> bool:
	return false


func covered_cells_at(hex: Vector2i, p_facing: int) -> Array[Vector2i]:
	if road == null:
		return []
	var start := hex + HexGrid.DIRECTIONS[posmod(p_facing, 6)]
	if not road.has_cell(start) or start == road.camp:
		return []
	return roll_path(start)


## Only facing road it can roll a boulder onto.
func can_stand_at(hex: Vector2i, p_facing: int) -> bool:
	return not covered_cells_at(hex, p_facing).is_empty()


func placement_hint() -> String:
	return "a free land hex facing the road"


func add_mod(mod: TowerMod) -> void:
	super(mod)
	_stretch_key = -1


func remove_mod(mod: TowerMod) -> void:
	super(mod)
	_stretch_key = -1


## The most road cells a boulder may roll while the road doesn't go uphill, or
## 0 if it stops as usual.
func rolls_on_cells() -> int:
	var most := 0
	for mod in mods:
		most = maxi(most, mod.rolls_on_cells())
	return most


## How much harder a boulder hits after every enemy it rolls over.
func boulder_gain() -> float:
	var gain := 0.0
	for mod in mods:
		gain += mod.boulder_gain()
	return gain


## The hexes it rolls over from `start` away from the camp, taking the longest branch at forks (see roll_cells_from()).
func roll_path(start: Vector2i) -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	for cell in roll_cells_from(road.get_cell(start)):
		hexes.append(cell.hex)
	return hexes


## The road cells it rolls over from `start` away from the camp, taking the
## longest branch at forks: roll_cells of them on level ground, up to twice as
## many downhill, and further with rolls_on_cells(). On a hex with road under a bridge too, it rolls on
## the ground road (RoadNetwork.get_cell()).
func roll_cells_from(start: RoadNetwork.Cell) -> Array[RoadNetwork.Cell]:
	var on := rolls_on_cells()
	var way := road.longest_way_up(start, maxi(roll_cells * 2, on))
	var left := roll_cells - 1.0
	for i in range(1, way.size()):
		var drop := _level_of(way[i - 1]) - _level_of(way[i])
		left -= clampf(1.0 - drop * slope_help, 0.25, 3.0)
		if left < -0.001 and (drop < 0 or i >= on):
			return way.slice(0, i)
	return way


## Levels the end of its stretch lies below the start.
func roll_drop() -> int:
	var start := road.get_cell(cell + HexGrid.DIRECTIONS[posmod(facing, 6)]) if road != null else null
	return _level_of(start) - _level_of(roll_cells_from(start)[-1]) if start != null else 0


## A bridge is as good as level 0: it hangs over the water.
func _level_of(road_cell: RoadNetwork.Cell) -> int:
	return grid.get_height(road_cell.hex)


func stat_rows() -> Array[PackedStringArray]:
	var rows := super()
	var drop := roll_drop()
	if drop != 0:
		rows.append(["Downhill" if drop > 0 else "Uphill", "%+d%% damage at the end" \
				% roundi((RollingBoulder.force_after(drop) - 1.0) * 100.0)])
	rows.append(["Rolls over", "%d hexes of road" % _targets.size()])
	if boulder_gain() > 0.0:
		rows.append(["Per enemy rolled over", "+%d%% damage" % roundi(boulder_gain() * 100.0)])
	return rows


func _physics_process(delta: float) -> void:
	# The stretch follows the road: work it out again when the road grows or
	# shrinks.
	if road != null:
		var key := road.addition_count() * 4096 + road.road_cells().size()
		if key != _stretch_key:
			_stretch_key = key
			_refresh_targets()
	super(delta)


func _attack() -> bool:
	if find_targets(1).is_empty():
		return false
	var path := roll_cells_from(road.get_cell(cell + HexGrid.DIRECTIONS[posmod(facing, 6)]))
	if path.size() < 2 or boulder_scene == null:
		return false
	var curve := road.route_along_cells(path).curve
	_roll(curve)
	for i in range(1, boulders_per_roll):
		# A method, not a lambda: the connection goes if the tower is sold.
		get_tree().create_timer(boulder_gap * i, false, true).timeout.connect(_roll_later.bind(curve))
	return true


func _roll_later(curve: Curve3D) -> void:
	if is_inside_tree() and not dormant:
		_roll(curve)


func _roll(curve: Curve3D) -> void:
	var boulder := boulder_scene.instantiate() as RollingBoulder
	boulder.route = curve
	boulder.map_transform = map_transform
	boulder.cell_length = cell_length
	boulder.damage = damage
	boulder.level_height = grid.height_step
	boulder.source = tally
	boulder.stagger_seconds = stagger_seconds
	boulder.knockback_cells = knockback_cells
	boulder.slow_factor = hit_slow_factor
	boulder.slow_seconds = hit_slow_seconds
	boulder.gain_per_enemy = boulder_gain()
	get_parent().add_child(boulder)
