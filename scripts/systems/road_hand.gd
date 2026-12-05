class_name RoadHand
extends RefCounted
## The road pieces the player holds. Cards are drawn at random from the
## pieces, more often the higher their weight. Playing a card draws new ones,
## up to the hand's size.

## The cards held, in the order they were drawn.
var cards: Array[RoadPiece] = []
var size: int
## Cards drawn every time one is played (never past `size`).
var draws_per_play: int
## The pieces that can be drawn (each RoadPiece.weight sets how often).
var pieces: Array[RoadPiece]

var _rng := RandomNumberGenerator.new()


## A `p_seed` of 0 picks a random one.
func _init(p_size: int, p_draws_per_play: int, p_pieces: Array[RoadPiece],
		p_seed: int = 0) -> void:
	size = p_size
	draws_per_play = p_draws_per_play
	pieces = p_pieces
	if p_seed != 0:
		_rng.seed = p_seed
	else:
		_rng.randomize()
	for i in size:
		cards.append(_draw())


## Removes the card at `index` and returns its piece, then draws new cards.
func play(index: int) -> RoadPiece:
	var piece: RoadPiece = cards.pop_at(index)
	for i in draws_per_play:
		if cards.size() < size:
			cards.append(_draw())
	return piece


## Puts `piece` back into the hand, such as a piece torn back off the road.
## The hand may then hold more than `size` cards; playing doesn't draw again
## until it is back under `size`.
func give_back(piece: RoadPiece) -> void:
	cards.append(piece)


## Throws the whole hand away and draws a new one.
func redraw() -> void:
	cards.clear()
	for i in size:
		cards.append(_draw())


func _draw() -> RoadPiece:
	var total := 0.0
	for piece in pieces:
		total += maxf(piece.weight, 0.0)
	var roll := _rng.randf() * total
	for piece in pieces:
		roll -= maxf(piece.weight, 0.0)
		if roll < 0.0:
			return piece
	return pieces[0]
