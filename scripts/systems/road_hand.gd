class_name RoadHand
extends RefCounted

var cards: Array[RoadPiece] = []
var basic: RoadPiece
var size: int
var pieces: Array[RoadPiece]

var helpful: Callable
var nudge_chance: float = 0.3
var nudge_step: float = 0.3

var _rng := RandomNumberGenerator.new()
var _chance := 0.0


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


func discard(index: int) -> void:
	cards.remove_at(index)
	_deal(mini(1, size - cards.size()))


func give_back(piece: RoadPiece) -> void:
	if piece != basic:
		cards.append(piece)


func redraw() -> void:
	cards.clear()
	_deal(size)


func current_nudge_chance() -> float:
	return _chance if _chance > 0.0 else nudge_chance


func _deal(count: int) -> void:
	if count <= 0:
		return
	var help := _nudge()
	for i in count:
		cards.append(help if i == 0 and help != null else _weighted(pieces))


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
		"chance": _chance,
		"seed": _rng.seed,
		"dice": _rng.state,
	}


func load_state(state: Dictionary) -> void:
	cards = _pieces_at(state["cards"])
	pieces = _pieces_at(state["pieces"])
	_chance = state["chance"]
	_rng.seed = state["seed"]
	_rng.state = state["dice"]


static func _pieces_at(paths: PackedStringArray) -> Array[RoadPiece]:
	var found: Array[RoadPiece] = []
	for path in paths:
		found.append(load(path))
	return found
