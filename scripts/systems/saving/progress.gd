class_name Progress
## What the player has achieved for good, over all games: the goals met on each
## island, and the renown they paid. Each pays only once.

const PATH := "user://progress.save"
const VERSION := 1

## Island id -> goal id -> renown it paid.
static var _earned: Dictionary = {}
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
	var error := SaveFile.write(PATH, {"version": VERSION, "earned": _earned})
	if error != OK:
		push_error("Progress couldn't be saved: %s" % error_string(error))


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


static func _sum(paid: Dictionary) -> int:
	return paid.values().reduce(func(sum: int, renown: int) -> int: return sum + renown, 0)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var data := SaveFile.read(PATH)
	if data.get("version") == VERSION:
		_earned = data["earned"]
