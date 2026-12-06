class_name Rockslide
extends ComboEffect
## Rockfall + roller: the rockfall keeps a boulder (a Barricade) wedged on the
## road cell the roller faces. Enemies have to stop and break it, queueing up
## on the roller's stretch, where its boulders roll into them. A broken
## barricade drops again after `rebuild_seconds`. Both towers keep working.

@export var barricade_scene: PackedScene
@export var rebuild_seconds: float = 10.0
## Seconds a new boulder takes to fall from the rockfall to the road.
@export var drop_seconds: float = 0.5

var barricade: Barricade

var _rockfall: RockfallTower
var _roller: RollerTower
var _rebuild_left := 0.0


func _ready() -> void:
	_rockfall = formation.member(RockfallTower) as RockfallTower
	_roller = formation.member(RollerTower) as RollerTower
	_drop()


func _process(delta: float) -> void:
	if barricade != null and is_instance_valid(barricade):
		return
	_rebuild_left -= delta
	if _rebuild_left <= 0.0:
		_drop()


## The road cell the barricade goes on: the one the roller faces.
func blocked_cell() -> Vector2i:
	return _roller.cell + HexGrid.DIRECTIONS[_roller.facing]


func _drop() -> void:
	var hex := blocked_cell()
	var road_cell := _roller.road.get_cell(hex) if _roller.road != null else null
	if road_cell == null:
		# The road there was torn back: try again later.
		_rebuild_left = rebuild_seconds
		return
	barricade = barricade_scene.instantiate() as Barricade
	barricade.cell = hex
	barricade.deck = road_cell.deck
	barricade.cell_length = _roller.cell_length
	barricade.broken.connect(_on_broken)
	add_child(barricade)
	var up := _roller.map_transform.basis.y.normalized()
	var landing := _roller.road_cell_position(road_cell) + up * barricade.radius_cells * _roller.cell_length
	# Falls from the rockfall onto the road.
	barricade.global_position = _rockfall.global_transform * (Vector3.UP * _rockfall.muzzle_height)
	create_tween().tween_property(barricade, "global_position", landing, drop_seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	triggered.emit()


func _on_broken() -> void:
	barricade = null
	_rebuild_left = rebuild_seconds


func _stop() -> void:
	# No new boulder from here on, even later this frame.
	set_process(false)
	if barricade != null and is_instance_valid(barricade):
		barricade.set_process(false)
		# Open the road at once, not at the end of the frame.
		barricade._exit_tree()
		barricade.queue_free()
	barricade = null
