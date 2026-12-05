class_name RoadPiece
extends Resource
## A road card: one or more cells laid in a row onto an open end of the road.
## Every open end points at one cell (see RoadNetwork.Exit): the piece's first
## cell goes there, and each of its cells sends the road on in a direction of
## its own, its exit. Pieces have no left or right: the player flips a piece
## either way when playing it (see variants()).

## One way of playing a piece: its turns and branches as drawn, or mirrored,
## with the piece's special rules.
class Way:
	var turns: Array[int] = []
	var branches: Array[int] = []
	## See RoadPiece.crosses_cliffs.
	var crosses_cliffs := false
	## See RoadPiece.crosses_water.
	var crosses_water := false
	## See RoadPiece.overpass.
	var overpass := false

	func _init(p_turns: Array[int], p_branches: Array[int] = []) -> void:
		turns = p_turns
		branches = p_branches


## Shown on the card.
@export var display_name: String = "Straight"
## Where each of the piece's cells sends the road on (its exit), as a turn in
## 60 degree steps from the way the road came into it: 0 straight on, 1 a
## gentle turn, 2 a sharp turn. The sign picks the side (positive is clockwise
## seen from above), but every piece can also be played mirrored, so only the
## shape matters. [0] is one straight cell, [1, -1] an S-bend, [1, 1, 1] a
## U-turn.
@export var turns: Array[int] = [0]
## Extra exits of the piece's last cell, as turns like those in `turns`: a fork.
## Each is an open end of its own. [] for no fork; turns [-1] with branches [1]
## is a Y.
@export var branches: Array[int] = []
## A ladder: may climb up or down cliffs (see HexGrid.is_cliff()), which no
## other piece can. Enemies climb it slowly (see Enemy.climb_speed).
@export var crosses_cliffs: bool = false
## A bridge: its cells may be on water, which no other piece's can.
@export var crosses_water: bool = false
## An overpass: between its first and second cell the road bridges over one
## cell of road already built, so a branch can cross another. The bridged
## cell must be road (not the camp or a settlement).
@export var overpass: bool = false
## How likely the piece is drawn, relative to the others.
@export_range(0.0, 10.0, 0.1) var weight: float = 1.0


## The ways the piece can be played: as drawn and mirrored. A piece that
## mirrors onto itself (a straight, a Y) has one.
func variants() -> Array[Way]:
	var ways: Array[Way] = [_way(turns, branches)]
	var mirrored := _way(_negated(turns), _negated(branches))
	if not _same(mirrored, ways[0]):
		ways.append(mirrored)
	return ways


## How many cells the piece adds.
func length() -> int:
	return turns.size()


func is_fork() -> bool:
	return not branches.is_empty()


## A short note on what's special about the piece, for its card, or "".
func special() -> String:
	if crosses_cliffs:
		return "climbs cliffs"
	if crosses_water:
		return "over water"
	if overpass:
		return "over the road"
	if is_fork():
		return "fork"
	return ""


func _way(way_turns: Array[int], way_branches: Array[int]) -> Way:
	var way := Way.new(way_turns, way_branches)
	way.crosses_cliffs = crosses_cliffs
	way.crosses_water = crosses_water
	way.overpass = overpass
	return way


static func _negated(values: Array[int]) -> Array[int]:
	var negated: Array[int] = []
	for value in values:
		negated.append(-value)
	return negated


## Whether two ways lay the same road: the same cells, and the same set of
## exits from the last one (a Y's two exits mirror onto each other).
static func _same(a: Way, b: Way) -> bool:
	if a.turns.slice(0, -1) != b.turns.slice(0, -1):
		return false
	var exits_a := a.branches.duplicate()
	exits_a.append(a.turns[-1])
	var exits_b := b.branches.duplicate()
	exits_b.append(b.turns[-1])
	exits_a.sort()
	exits_b.sort()
	return exits_a == exits_b
