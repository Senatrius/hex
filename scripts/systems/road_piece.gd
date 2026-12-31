class_name RoadPiece
extends Resource

const ANY_WAY: Array[int] = [0, 1, 2, -2, -1]

class Way:
	var turns: Array[int] = []
	var branches: Array[int] = []
	var crosses_cliffs := false
	var bridge := false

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
## A single cell that can be turned to every way on, instead of only mirrored.
## `turns` doesn't matter then.
@export var turns_any_way: bool = false
## A ladder: may climb up or down cliffs (see HexGrid.is_cliff()), which no
## other piece can. Enemies climb it slowly (see Enemy.climb_speed).
@export var crosses_cliffs: bool = false
## A bridge: where a cell can't be road on the ground, it may be a deck
## spanning water, a cliff drop or the player's own road, at the level the
## bridge took off from (see RoadNetwork). Elsewhere it is plain road.
@export var bridge: bool = false
## How likely the piece is drawn, relative to the others.
@export_range(0.0, 10.0, 0.1) var weight: float = 1.0


func variants() -> Array[Way]:
	var ways: Array[Way] = []
	if turns_any_way:
		for turn in ANY_WAY:
			ways.append(_way([turn], []))
		return ways
	ways.append(_way(turns, branches))
	var mirrored := _way(_negated(turns), _negated(branches))
	if not _same(mirrored, ways[0]):
		ways.append(mirrored)
	return ways


func length() -> int:
	return turns.size()


func is_fork() -> bool:
	return not branches.is_empty()


func special() -> String:
	if turns_any_way:
		return "any turn"
	if crosses_cliffs:
		return "climbs cliffs"
	if bridge:
		return "bridge"
	if is_fork():
		return "fork"
	return ""


func _way(way_turns: Array[int], way_branches: Array[int]) -> Way:
	var way := Way.new(way_turns, way_branches)
	way.crosses_cliffs = crosses_cliffs
	way.bridge = bridge
	return way


static func _negated(values: Array[int]) -> Array[int]:
	var negated: Array[int] = []
	for value in values:
		negated.append(-value)
	return negated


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
