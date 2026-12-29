class_name RunLog
extends Node
## Writes down how a game went, for balancing: which towers stood when and what
## they did, wave by wave. One JSON file per game in DIR, written again after
## every wave, so a game given up halfway is in it too. A game that is left and
## loaded goes on in the same file.
##
## Only in debug builds: in a released game this does nothing.
##
## Scene setup: a node with this script in the main scene, last in IslandSave's
## `systems` (it looks up the towers and formations those load).

const DIR := "user://run_logs"
const VERSION := 1

@export var run: IslandRun
@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
@export var treasury: Treasury
@export var formation_system: FormationSystem
@export var settlement_growth: SettlementGrowth
@export var landmark_system: LandmarkSystem


## A tower or a combo: `entry` is what goes into the file.
class Subject:
	var entry: Dictionary
	var tally: TowerTally

	func _init(p_entry: Dictionary, p_tally: TowerTally) -> void:
		entry = p_entry
		tally = p_tally

	func update() -> void:
		entry["damage"] = roundi(tally.total_damage)
		entry["kills"] = tally.kills


var _data: Dictionary = {}
var _file := ""
var _towers: Dictionary[Tower, Subject] = {}
var _formations: Dictionary[Formation, Subject] = {}
var _gold := 0
var _seconds := 0.0


func _ready() -> void:
	set_process(is_on())
	if not is_on() or run.island == null:
		return
	_begin()
	treasury.gold_changed.connect(_on_gold_changed)
	tower_builder.tower_built.connect(_on_tower_built)
	tower_builder.tower_levelled.connect(_on_tower_levelled)
	tower_builder.tower_sold.connect(_on_tower_sold)
	formation_system.formed.connect(_on_formed)
	formation_system.broken.connect(_on_broken)
	wave_spawner.siege_won.connect(func(site: MapSite) -> void: _note("took %s" % _name_of(site)))
	wave_spawner.siege_broken.connect(func(site: MapSite) -> void: _note("siege of %s failed" % _name_of(site)))
	wave_spawner.settlement_raided.connect(func(site: MapSite) -> void: _note("%s raided" % _name_of(site)))
	wave_spawner.road_builder.road_skipped.connect(_note.bind("skipped the road"))
	landmark_system.chest_opened.connect(func(_chest: Chest) -> void: _note("opened a chest"))
	settlement_growth.building_built.connect(
			func(site: MapSite, building: Building, _hex: Vector2i) -> void:
				_note("built %s in %s" % [building.display_name, _name_of(site)]))
	# After everyone else has dealt with the end of the wave.
	wave_spawner.wave_finished.connect(func(wave: int) -> void: _on_wave_finished.call_deferred(wave))
	run.camp_lost.connect(_on_camp_lost)


func _process(delta: float) -> void:
	_seconds += GameSpeed.real_seconds(delta)


static func is_on() -> bool:
	return OS.is_debug_build()


## Shows the player where the files are.
static func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	OS.shell_open(ProjectSettings.globalize_path(DIR))


func _begin() -> void:
	var time := Time.get_datetime_string_from_system().replace(":", "-")
	_file = "%s/%s_%s.json" % [DIR, time, run.island.id]
	_gold = treasury.gold
	_data = {
		"version": VERSION,
		"island": run.island.display_name,
		"origin": run.island.origin(),
		"difficulty": run.difficulty.display_name,
		"started": time,
		"tried_everything": Settings.tries_everything(),
		"result": "",
		"won_in_wave": 0,
		"camp_fell_in_wave": 0,
		"minutes_played": 0.0,
		"gold_earned": 0,
		"gold_spent": 0,
		"events": [],
		"by_kind": {},
		"towers": [],
		"combos": [],
		"waves": [],
	}


func _name_of(site: MapSite) -> String:
	if site.is_capital():
		return "the capital"
	return "the %s" % (site.kind_name if not site.kind_name.is_empty() else "settlement")


func _note(text: String) -> void:
	_data["events"].append({"wave": wave_spawner.wave, "what": text})


## Selling counts as spending less, not as earning.
func _on_gold_changed(gold: int) -> void:
	if gold > _gold:
		_data["gold_earned"] += gold - _gold
	else:
		_data["gold_spent"] += _gold - gold
	_gold = gold


func _on_tower_built(tower: Tower) -> void:
	var entry := {
		"kind": tower.display_name,
		"hex": [tower.cell.x, tower.cell.y],
		"built_after_wave": wave_spawner.wave,
		"sold_after_wave": null,
		"level": tower.level,
		"levels": [],
		"gold": tower.cost + tower.invested,
	}
	_data["towers"].append(entry)
	_towers[tower] = Subject.new(entry, tower.tally)


func _on_tower_levelled(tower: Tower) -> void:
	if not _towers.has(tower):
		return
	var entry := _towers[tower].entry
	entry["level"] = tower.level
	entry["gold"] = tower.cost + tower.invested
	entry["perks"] = tower.perks.map(func(perk: TowerPerk) -> String: return perk.display_name)
	entry["levels"].append([wave_spawner.wave, tower.level])


func _on_tower_sold(tower: Tower) -> void:
	if not _towers.has(tower):
		return
	# The refund came in as earned.
	var refund := tower_builder.refund_for(tower)
	_data["gold_earned"] -= refund
	_data["gold_spent"] -= refund
	_towers[tower].entry["sold_after_wave"] = wave_spawner.wave
	_towers[tower].update()
	_towers.erase(tower)


func _on_formed(formation: Formation) -> void:
	var entry := {
		"kind": formation.recipe.display_name,
		"hex": [formation.core.cell.x, formation.core.cell.y],
		"formed_after_wave": wave_spawner.wave,
		"broken_after_wave": null,
	}
	_data["combos"].append(entry)
	_formations[formation] = Subject.new(entry, formation.tally)


func _on_broken(formation: Formation) -> void:
	if not _formations.has(formation):
		return
	_formations[formation].entry["broken_after_wave"] = wave_spawner.wave
	_formations[formation].update()
	_formations.erase(formation)


func _on_wave_finished(wave: int) -> void:
	_update()
	var road := wave_spawner.road_builder.network
	var levels := {}
	for tower in _towers:
		levels.get_or_add(tower.display_name, []).append(tower.level)
	_data["waves"].append({
		"wave": wave,
		"camp_health": wave_spawner.camp_health,
		"kills": run.kills,
		"gold": treasury.gold,
		"gold_earned": _data["gold_earned"],
		"gold_spent": _data["gold_spent"],
		"road_hexes": road.road_cells().size() if road != null else 0,
		"tower_levels": levels,
		"damage_so_far": _damage_by_kind(),
	})
	if run.won and _data["won_in_wave"] == 0:
		_data["won_in_wave"] = wave
	_write()


func _on_camp_lost() -> void:
	_data["camp_fell_in_wave"] = wave_spawner.wave
	_update()
	_write()


func _update() -> void:
	for subject: Subject in _towers.values() + _formations.values():
		subject.update()
	_data["minutes_played"] = snappedf(_seconds / 60.0, 0.1)
	var by_kind := {}
	for entry: Dictionary in _data["towers"]:
		var sum: Dictionary = by_kind.get_or_add(entry["kind"], {"built": 0, "gold": 0, "damage": 0, "kills": 0})
		sum["built"] += 1
		if entry["sold_after_wave"] == null:
			sum["gold"] += entry["gold"]
		sum["damage"] += entry["damage"]
		sum["kills"] += entry["kills"]
	_data["by_kind"] = by_kind


func _damage_by_kind() -> Dictionary:
	var damage := {}
	for entry: Dictionary in _data["towers"] + _data["combos"]:
		damage[entry["kind"]] = damage.get(entry["kind"], 0) + entry["damage"]
	return damage


func _result() -> String:
	var parts: PackedStringArray = []
	if _data["won_in_wave"] > 0:
		parts.append("won in wave %d" % _data["won_in_wave"])
	if _data["camp_fell_in_wave"] > 0:
		parts.append("camp fell in wave %d" % _data["camp_fell_in_wave"])
	return ", then ".join(parts) if not parts.is_empty() else "unfinished, wave %d" % wave_spawner.wave


func _write() -> void:
	_data["result"] = _result()
	DirAccess.make_dir_recursive_absolute(DIR)
	var file := FileAccess.open(_file, FileAccess.WRITE)
	if file == null:
		push_warning("No run log: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(_data, "\t", false))


func save_state() -> Dictionary:
	if _data.is_empty():
		return {}
	_update()
	return {"file": _file, "seconds": _seconds, "data": _data.duplicate(true)}


func load_state(state: Dictionary) -> void:
	if state.is_empty() or _data.is_empty():
		return
	_file = state["file"]
	_seconds = state["seconds"]
	_data = state["data"].duplicate(true)
	_gold = treasury.gold
	# What stands now was noted as new while it loaded: back to its own entry.
	_towers.clear()
	for entry: Dictionary in _data["towers"]:
		var tower: Tower = tower_builder.towers.get(_hex_of(entry))
		if tower != null and entry["sold_after_wave"] == null:
			_towers[tower] = Subject.new(entry, tower.tally)
	_formations.clear()
	for entry: Dictionary in _data["combos"]:
		for formation in formation_system.formations:
			if entry["broken_after_wave"] == null and formation.core.cell == _hex_of(entry):
				_formations[formation] = Subject.new(entry, formation.tally)


static func _hex_of(entry: Dictionary) -> Vector2i:
	return Vector2i(entry["hex"][0], entry["hex"][1])
