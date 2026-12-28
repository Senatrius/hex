class_name IslandRun
extends Node
## One game on an island: follows its goals, and says when it is over. Taking
## the capital wins it; the player may then play on for the goals that stay
## open. What was reached by then stays reached, even if the camp falls later.
## IslandScreen shows it all.
##
## An endless island has nothing to win: the game goes on until the camp falls,
## and the furthest wave cleared is kept (EndlessRecords).
##
## Scene setup: a node with this script in the main scene.

## A goal was met or may have come closer.
signal goals_changed
## The wave in which the capital was taken is over.
signal island_won
## The camp fell.
signal camp_lost

@export var wave_spawner: WaveSpawner
@export var landmark_system: LandmarkSystem

## Set by IslandScene, before anything is ready.
var island: Island
## What the player chose. Set by IslandScene too.
var difficulty: Difficulty
## The capital is taken.
var won := false
## The camp has fallen.
var over := false
var full_camp_health := 0
## Enemies killed so far.
var kills := 0
## An endless game got further than any before it.
var is_record := false

var _met: Dictionary[IslandGoal, bool] = {}
var _announced := false
## Ids of the goals that had paid their renown before this game.
var _paid_before: Array = []


func _ready() -> void:
	full_camp_health = wave_spawner.camp_health
	if island != null:
		_paid_before = Progress.goals_met(island)
	wave_spawner.island_captured.connect(_on_island_captured)
	wave_spawner.siege_won.connect(func(_site: MapSite) -> void: _look_again())
	wave_spawner.wave_started.connect(func(_wave: int) -> void: goals_changed.emit())
	wave_spawner.wave_finished.connect(_on_wave_finished)
	wave_spawner.camp_destroyed.connect(_on_camp_destroyed)
	wave_spawner.enemy_spawned.connect(_on_enemy_spawned)
	landmark_system.chest_opened.connect(func(_chest: Chest) -> void: _look_again())
	landmark_system.landmarks_changed.connect(_look_again)


## Whether `goal` is reached for good. Those judged at the win aren't before
## it, however well it looks.
func is_met(goal: IslandGoal) -> bool:
	return _met.has(goal)


## Whether `goal` can't be reached any more in this game.
func is_missed(goal: IslandGoal) -> bool:
	return not is_met(goal) and (over or (won and not goal.stays_open()) \
			or goal.is_out_of_reach(self))


## Whether `goal` paid its renown in an earlier game. It pays only once.
func has_paid_before(goal: IslandGoal) -> bool:
	return _paid_before.has(goal.id)


## Whether the island hadn't been won in any game before this one.
func is_first_win() -> bool:
	return won and _paid_before.is_empty()


## The renown this game has brought: none unless the island is won.
func renown() -> int:
	var sum := 0
	if won:
		for goal in _met:
			if not has_paid_before(goal):
				sum += goal.renown
	return sum


func road() -> RoadNetwork:
	return wave_spawner.road_builder.network


func opened_chests() -> int:
	return landmark_system.chests().filter(func(chest: Chest) -> bool: return chest.opened).size()


## Settlements on the island, not counting the capital.
func settlement_count() -> int:
	return wave_spawner.road_builder.map.sites.filter(
			func(site: MapSite) -> bool: return site.is_settlement() and not site.is_capital()).size()


func captured_settlements() -> int:
	if road() == null:
		return 0
	return road().captured.keys().filter(
			func(index: int) -> bool: return not road().sites[index].is_capital()).size()


func _look_again() -> void:
	if island == null:
		return
	for goal in island.goals:
		if goal.stays_open() and not over and goal.is_met(self):
			_met[goal] = true
	_collect()
	goals_changed.emit()


## Pays the renown of the goals met, for good.
func _collect() -> void:
	if won:
		Progress.earn(island, _met.keys())


func _on_enemy_spawned(enemy: Enemy) -> void:
	enemy.died.connect(func(_enemy: Enemy) -> void: kills += 1)
	enemy.reached_camp.connect(func(_enemy: Enemy) -> void: goals_changed.emit())


func _on_island_captured() -> void:
	if won or island == null or island.is_endless():
		return
	won = true
	for goal in island.goals:
		if goal.is_met(self):
			_met[goal] = true
	_collect()
	goals_changed.emit()


func _on_wave_finished(wave: int) -> void:
	if island is EndlessIsland and EndlessRecords.report(island, wave):
		is_record = true
	goals_changed.emit()
	if won and not _announced:
		_announced = true
		island_won.emit()


func _on_camp_destroyed() -> void:
	over = true
	_announced = true
	goals_changed.emit()
	camp_lost.emit()


func save_state() -> Dictionary:
	return {
		"won": won,
		"kills": kills,
		"is_record": is_record,
		"met": _met.keys().map(func(goal: IslandGoal) -> StringName: return goal.id),
		"paid_before": _paid_before,
	}


func load_state(state: Dictionary) -> void:
	won = state["won"]
	# Its results have been shown.
	_announced = won
	kills = state["kills"]
	is_record = state.get("is_record", false)
	_paid_before = state["paid_before"]
	_met.clear()
	for goal in island.goals:
		if state["met"].has(goal.id):
			_met[goal] = true
	goals_changed.emit()
