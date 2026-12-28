class_name TurningPlate
extends RoadWork
## A steel plate over a bend of the road that sends ballista bolts round it (see
## Deflector).

@export var deflector: Deflector


func _ready() -> void:
	_find_ways()
	system.road_builder.road_changed.connect(_find_ways)


func _find_ways() -> void:
	var road := system.road_builder.network
	if road == null or not road.has_ground_cell(hex):
		return
	var cell := road.get_cell(hex)
	var next: Array[Vector2i] = []
	if cell.previous != null:
		next.append(cell.previous.hex)
	for direction: int in cell.exits:
		next.append(hex + HexGrid.DIRECTIONS[direction])
	var grid := system.map().grid
	deflector.ways.clear()
	for other in next:
		var way := system.map().global_transform.basis * (grid.axial_to_world(other) - grid.axial_to_world(hex))
		way.y = 0.0
		deflector.ways.append(way.normalized())


func _physics_process(_delta: float) -> void:
	# It is for bolts, not for who walks here.
	pass
