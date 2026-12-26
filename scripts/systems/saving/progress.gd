class_name Progress
## What the player has achieved for good, over all games: the goals met on each
## island, the renown they paid, and what was unlocked with it. Each goal pays
## only once.

const PATH := "user://progress.save"
const VERSION := 1

## Island id -> goal id -> renown it paid.
static var _earned: Dictionary = {}
## Unlock id -> renown paid for it, so a later change of price takes nothing
## back.
static var _bought: Dictionary = {}
static var _loaded := false


## Pays for those of `goals` that haven't paid on `island` before.
static func earn(island: Island, goals: Array[IslandGoal]) -> void:
	_load()
	var paid: Dictionary = _earned.get_or_add(island.id, {})
	var before := paid.size()
	for goal in goals:
		if not paid.has(goal.id):
			paid[goal.id] = goal.renown
	if paid.size() == before:
		return
	_save()


## The ids of the goals that have paid on `island`.
static func goals_met(island: Island) -> Array:
	_load()
	return _earned.get(island.id, {}).keys()


static func renown_on(island: Island) -> int:
	_load()
	return _sum(_earned.get(island.id, {}))


static func total_renown() -> int:
	_load()
	var total := 0
	for island: StringName in _earned:
		total += _sum(_earned[island])
	return total


## Won in this or an earlier game: goals only pay once the capital is taken.
static func has_won(island: Island) -> bool:
	return not goals_met(island).is_empty()


## The renown not spent yet. Spending doesn't count against opening islands.
static func renown_left() -> int:
	_load()
	return total_renown() - _sum(_bought)


static func has_bought(unlock: Unlock) -> bool:
	_load()
	return _bought.has(unlock.id)


## Pays for `unlock`, for good. Returns whether there was enough renown.
static func buy(unlock: Unlock) -> bool:
	if has_bought(unlock) or renown_left() < unlock.cost:
		return false
	_bought[unlock.id] = unlock.cost
	_save()
	return true


static func _save() -> void:
	var error := SaveFile.write(PATH, {"version": VERSION, "earned": _earned, "bought": _bought})
	if error != OK:
		push_error("Progress couldn't be saved: %s" % error_string(error))


static func _sum(paid: Dictionary) -> int:
	return paid.values().reduce(func(sum: int, renown: int) -> int: return sum + renown, 0)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data := SaveFile.read(PATH)
	if data.get("version") == VERSION:
		_earned = data["earned"]
		_bought = data.get("bought", {})
