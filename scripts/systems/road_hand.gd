class_name RoadHand
extends RefCounted
## The road pieces the player holds. Playing a card draws new ones, up to the
## hand's size.
##
## Draws come from a shuffle bag by default: a deck holding each piece a number
## of times in proportion to its weight, dealt in a random order and refilled
## when empty. So the mix over a bag is fixed: streaks of one card are rare and
## a missing card is sure to come. (INDEPENDENT draws each card at random by
## weight instead.)
##
## A nudge can help out when the road needs a special card: each time cards
## are drawn (a play, or a whole redraw), `helpful` is asked which pieces would
## help (given the hand), and if any, one of the cards drawn becomes one of
## them with `nudge_chance`. Each time that misses the chance rises by
## `nudge_step`, so it never takes long; it starts over once it hits or the
## need goes away. Nudged cards don't come out of the bag.

enum DrawMode {
	## Dealt from a shuffled deck built from the weights.
	SHUFFLE_BAG,
	## Each card drawn at random by weight.
	INDEPENDENT,
}

## The cards held, in the order they were drawn.
var cards: Array[RoadPiece] = []
var size: int
## Cards drawn every time one is played (never past `size`).
var draws_per_play: int
## The pieces that can be drawn (each RoadPiece.weight sets how often).
var pieces: Array[RoadPiece]
var mode: DrawMode
## Bag copies of a piece per 1.0 of its weight (rounded; at least one for any
## weight above 0).
var copies_per_weight: float

## Pieces that would help now, given the cards held: func(held:
## Array[RoadPiece]) -> Array[RoadPiece]. Empty means no help is needed. Not
## set means no nudging.
var helpful: Callable
var nudge_chance: float = 0.3
var nudge_step: float = 0.3

var _rng := RandomNumberGenerator.new()
var _bag: Array[RoadPiece] = []
var _chance := 0.0


## A `p_seed` of 0 picks a random one. Set `helpful` (and the nudge numbers)
## after making it: the first hand is dealt before there's a road to help with.
func _init(p_size: int, p_draws_per_play: int, p_pieces: Array[RoadPiece],
		p_seed: int = 0, p_mode: DrawMode = DrawMode.SHUFFLE_BAG,
		p_copies_per_weight: float = 3.0) -> void:
	size = p_size
	draws_per_play = p_draws_per_play
	pieces = p_pieces
	mode = p_mode
	copies_per_weight = p_copies_per_weight
	if p_seed != 0:
		_rng.seed = p_seed
	else:
		_rng.randomize()
	_deal(size)


## Removes the card at `index` and returns its piece, then draws new cards.
func play(index: int) -> RoadPiece:
	var piece: RoadPiece = cards.pop_at(index)
	_deal(mini(draws_per_play, size - cards.size()))
	return piece


## Throws the card at `index` away and draws one in its place (none if the hand
## is over its size).
func discard(index: int) -> void:
	cards.remove_at(index)
	_deal(mini(1, size - cards.size()))


## Puts `piece` back into the hand, such as a piece torn back off the road.
## The hand may then hold more than `size` cards; playing doesn't draw again
## until it is back under `size`.
func give_back(piece: RoadPiece) -> void:
	cards.append(piece)


## Shuffles `piece` into the draws, starting with the bag being dealt.
func add_piece(piece: RoadPiece) -> void:
	if pieces.has(piece):
		return
	pieces.append(piece)
	if mode == DrawMode.SHUFFLE_BAG and not _bag.is_empty():
		for i in _copies(piece):
			_bag.insert(_rng.randi_range(0, _bag.size()), piece)


## Takes `piece` out of the draws. Copies already in the hand stay.
func remove_piece(piece: RoadPiece) -> void:
	pieces.erase(piece)
	_bag = _bag.filter(func(other: RoadPiece) -> bool: return other != piece)


## Throws the whole hand away and draws a new one (one nudge check, not one
## per card).
func redraw() -> void:
	cards.clear()
	_deal(size)


## The cards left in the bag before it refills (empty with INDEPENDENT draws).
func bag() -> Array[RoadPiece]:
	return _bag.duplicate()


## The chance the next draw is nudged, if help is needed then.
func current_nudge_chance() -> float:
	return _chance if _chance > 0.0 else nudge_chance


## Draws `count` cards, one of them nudged if the dice say so.
func _deal(count: int) -> void:
	if count <= 0:
		return
	var help := _nudge()
	for i in count:
		cards.append(help if i == 0 and help != null else _draw())


## The helpful piece to deal this time, or null.
func _nudge() -> RoadPiece:
	var options: Array[RoadPiece] = []
	if helpful.is_valid():
		options = helpful.call(cards)
	if options.is_empty():
		_chance = 0.0
		return null
	var chance := current_nudge_chance()
	if _rng.randf() < chance:
		_chance = 0.0
		return _weighted(options)
	_chance = minf(chance + nudge_step, 1.0)
	return null


func _draw() -> RoadPiece:
	if mode == DrawMode.INDEPENDENT:
		return _weighted(pieces)
	if _bag.is_empty():
		_fill_bag()
	if _bag.is_empty():
		return _weighted(pieces)
	return _bag.pop_back()


func _fill_bag() -> void:
	for piece in pieces:
		for i in _copies(piece):
			_bag.append(piece)
	# Fisher–Yates with our own generator, so a seed gives the same order.
	for i in range(_bag.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap := _bag[i]
		_bag[i] = _bag[j]
		_bag[j] = swap


## How many of `piece` a full bag holds.
func _copies(piece: RoadPiece) -> int:
	return maxi(roundi(piece.weight * copies_per_weight), 1) if piece.weight > 0.0 else 0


## One of `options` at random by weight.
func _weighted(options: Array[RoadPiece]) -> RoadPiece:
	var total := 0.0
	for piece in options:
		total += maxf(piece.weight, 0.0)
	if total <= 0.0:
		return options[_rng.randi_range(0, options.size() - 1)]
	var roll := _rng.randf() * total
	for piece in options:
		roll -= maxf(piece.weight, 0.0)
		if roll < 0.0:
			return piece
	return options[-1]


func save_state() -> Dictionary:
	return {
		"cards": SaveFile.paths_of(cards),
		"bag": SaveFile.paths_of(_bag),
		"pieces": SaveFile.paths_of(pieces),
		"chance": _chance,
		"seed": _rng.seed,
		"dice": _rng.state,
	}


func load_state(state: Dictionary) -> void:
	cards = _pieces_at(state["cards"])
	_bag = _pieces_at(state["bag"])
	pieces = _pieces_at(state["pieces"])
	_chance = state["chance"]
	_rng.seed = state["seed"]
	_rng.state = state["dice"]


static func _pieces_at(paths: PackedStringArray) -> Array[RoadPiece]:
	var found: Array[RoadPiece] = []
	for path in paths:
		found.append(load(path))
	return found
