class_name RoadHand
extends RefCounted
## The road pieces the player holds. Cards are drawn at random from the piece
## types, more often the higher their weight. Playing a card draws new ones,
## up to the hand's size.

## RoadNetwork.Piece values, in the order they were drawn.
var cards: Array[int] = []
var size: int
## Cards drawn every time one is played (never past `size`).
var draws_per_play: int
## RoadNetwork.Piece -> how likely it is drawn, relative to the others.
var weights: Dictionary[int, float]

var _rng := RandomNumberGenerator.new()


## A `p_seed` of 0 picks a random one.
func _init(p_size: int, p_draws_per_play: int, p_weights: Dictionary[int, float],
		p_seed: int = 0) -> void:
	size = p_size
	draws_per_play = p_draws_per_play
	weights = p_weights
	if p_seed != 0:
		_rng.seed = p_seed
	else:
		_rng.randomize()
	for i in size:
		cards.append(_draw())


## Removes the card at `index` and returns its piece, then draws new cards.
func play(index: int) -> int:
	var piece: int = cards.pop_at(index)
	for i in draws_per_play:
		if cards.size() < size:
			cards.append(_draw())
	return piece


## Throws the whole hand away and draws a new one.
func redraw() -> void:
	cards.clear()
	for i in size:
		cards.append(_draw())


func _draw() -> int:
	var total := 0.0
	for piece: int in weights:
		total += maxf(weights[piece], 0.0)
	var roll := _rng.randf() * total
	for piece: int in weights:
		roll -= maxf(weights[piece], 0.0)
		if roll < 0.0:
			return piece
	return weights.keys()[0]
