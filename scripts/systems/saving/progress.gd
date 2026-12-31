class_name Progress

const PATH := "user://progress.save"
const VERSION := 1

static var _earned: Dictionary = {}
static var _bought: Dictionary = {}
static var _loaded := false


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


static func has_won(island: Island) -> bool:
	return not goals_met(island).is_empty()


static func renown_left() -> int:
	_load()
	return total_renown() - _sum(_bought)


static func has_bought(unlock: Unlock) -> bool:
	_load()
	return _bought.has(unlock.id)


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
