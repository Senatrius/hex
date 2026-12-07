class_name WaveSetPiece
extends Resource
## A wave made by hand: exactly these enemies (before the branching extra),
## whatever the generator would have sent. For predictable early waves and
## planned moments (a kind's first showing, a boss).

@export_range(1, 1000) var wave: int = 1
@export var groups: Array[WaveGroup] = []
