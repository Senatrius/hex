class_name RoadHand
extends RefCounted

var cards: Array[RoadPiece] = []
var basic: RoadPiece
var size: int
var pieces: Array[RoadPiece]

var helpful: Callable

var _rng := RandomNumberGenerator.new()


func _init(p_size: int, p_basic: RoadPiece, p_pieces: Array[RoadPiece], p_seed: int = 0) -> void:
	size = p_size
	basic = p_basic
	pieces = p_pieces
	if p_seed != 0:
		_rng.seed = p_seed
	else:
		_rng.randomize()
	_deal(size)


func count() -> int:
	return cards.size() + 1


func piece_at(index: int) -> RoadPiece:
	return cards[index] if index < cards.size() else basic


func play(index: int) -> RoadPiece:
	if index >= cards.size():
		return basic
	var piece: RoadPiece = cards.pop_at(index)
	_deal(mini(1, size - cards.size()))
	return piece


func can_swap() -> bool:
	return not _others().is_empty()


func swap(index: int) -> void:
	_deal(1)
	cards.remove_at(index)


func give_back(piece: RoadPiece) -> void:
	if piece != basic and not cards.has(piece):
		cards.append(piece)


func redraw() -> void:
	cards.clear()
	_deal(size)


func _others() -> Array[RoadPiece]:
	return pieces.filter(func(piece: RoadPiece) -> bool: return not cards.has(piece))


func _deal(count: int) -> void:
	for i in count:
		var options: Array[RoadPiece] = []
		if helpful.is_valid():
			options = helpful.call(cards)
		if options.is_empty():
			options = _others()
		if not options.is_empty():
			cards.append(_weighted(options))


func _weighted(options: Array[RoadPiece]) -> RoadPiece:
	var total := 0.0
	for piece in options:
		total += piece.weight
	var roll := _rng.randf() * total
	for piece in options:
		roll -= piece.weight
		if roll < 0.0:
			return piece
	return options[-1]


func save_state() -> Dictionary:
	return {
		"cards": SaveFile.paths_of(cards),
		"pieces": SaveFile.paths_of(pieces),
		"seed": _rng.seed,
		"dice": _rng.state,
	}


func load_state(state: Dictionary) -> void:
	cards = _pieces_at(state["cards"])
	pieces = _pieces_at(state["pieces"])
	_rng.seed = state["seed"]
	_rng.state = state["dice"]


static func _pieces_at(paths: PackedStringArray) -> Array[RoadPiece]:
	var found: Array[RoadPiece] = []
	for path in paths:
		found.append(load(path))
	return found
