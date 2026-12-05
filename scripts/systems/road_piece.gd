class_name RoadPiece
extends Resource
## A road card: one or more cells laid in a row from an open end of the road.
## Pieces have no left or right: the player flips a piece's turns either way
## when playing it (see variants()).

## Shown on the card.
@export var display_name: String = "Straight"
## How the road turns entering each of the piece's cells, in 60 degree steps,
## from the way it was heading: 0 straight on, 1 a gentle turn, 2 a sharp
## turn. The sign picks the side (positive is clockwise seen from above), but
## every piece can also be played mirrored, so only the shape matters. [0] is
## one straight cell, [1, -1] an S-bend, [1, 1, 1] a U-turn.
@export var turns: Array[int] = [0]
## A ladder: may climb up or down cliffs (see HexGrid.is_cliff()), which no
## other piece can. Enemies climb it slowly (see Enemy.climb_speed).
@export var crosses_cliffs: bool = false
## How likely the piece is drawn, relative to the others.
@export_range(0.0, 10.0, 0.1) var weight: float = 1.0


## The ways the piece can be played: its turns as drawn and mirrored. A piece
## that mirrors onto itself (a straight) has one.
func variants() -> Array[Array]:
	var mirrored: Array[int] = []
	for turn in turns:
		mirrored.append(-turn)
	var ways: Array[Array] = [turns]
	if mirrored != turns:
		ways.append(mirrored)
	return ways


## How many cells the piece adds.
func length() -> int:
	return turns.size()
