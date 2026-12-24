class_name RewardSystem
extends Node
## What capturing settlements gives. Every settlement but the capital is one of
## a few kinds (a Forge, a Workshop...), each a RewardPool, shown on the map
## before it is besieged. A capture pays renown (meta currency, kept between
## islands once there is a voyage) and lets the settlement add buildings (see
## SettlementGrowth), whose rewards run here for the whole island.
## The UI is a placeholder until there is a proper HUD.

signal renown_changed(renown: int)
## Every settlement has its kind (see pool_of()).
signal pools_assigned
signal reward_started(reward: Reward)
signal reward_stopped(reward: Reward)

@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
## Formation towers get tower rewards too. Optional.
@export var formation_system: FormationSystem
## The kinds of settlement (resources/rewards/pools/). They are handed out in
## turn over the settlements in order of position, so every kind shows up once
## there are enough settlements. Which kind comes first depends on where the
## settlements are, so islands with few of them don't all miss the same one;
## on the same map it is always the same. The capital has none (capturing it ends the island). No preloaded
## default: rewards refer back to this script, and preloading them here would
## be a load cycle.
@export var settlement_pools: Array[RewardPool] = []
## What the meta currency is called on screen.
@export var currency_name: String = "Renown"

## Meta currency earned so far.
var renown := 0
## Rewards switched on right now, in the order they were.
var active: Array[Reward] = []
## Each settlement's kind, by site index (see _assign_pools()).
var pools: Dictionary[int, RewardPool] = {}
## Effects running, by the reward that started each (see EffectReward).
var effects: Dictionary[Reward, RewardEffect] = {}

var _renown_label: Label


func _ready() -> void:
	_build_ui()
	road_builder().map.sites_changed.connect(_assign_pools)
	_assign_pools()
	wave_spawner.siege_won.connect(func(site: MapSite) -> void: earn_renown(site.feature.renown))
	if tower_builder != null:
		tower_builder.tower_built.connect(_on_tower_added)
	if formation_system != null:
		formation_system.formed.connect(func(formation: Formation) -> void:
			# A combo (LINK) adds no tower.
			if formation.tower != null:
				_on_tower_added(formation.tower))


## What kind of settlement `site` is, or null (treasures, the capital).
func pool_of(site: MapSite) -> RewardPool:
	return pools.get(site.index)


## Switches `reward` on for the whole island.
func start(reward: Reward) -> void:
	if reward == null or active.has(reward):
		return
	active.append(reward)
	reward.on_started(self)
	reward_started.emit(reward)


## Switches `reward` off again.
func stop(reward: Reward) -> void:
	if not active.has(reward):
		return
	active.erase(reward)
	reward.on_stopped(self)
	reward_stopped.emit(reward)


## Sets `effect` running for `reward`.
func start_effect(reward: Reward, effect: RewardEffect) -> void:
	stop_effect(reward)
	effect.system = self
	effects[reward] = effect
	add_child(effect)


## Ends the effect `reward` has running, if any.
func stop_effect(reward: Reward) -> void:
	var effect: RewardEffect = effects.get(reward)
	if effect == null:
		return
	effects.erase(reward)
	effect.stop()
	# Out of the tree at once: it mustn't act for the rest of the frame.
	remove_child(effect)
	effect.queue_free()


## The road builder (and through it the map and the road network).
func road_builder() -> RoadBuilder:
	return wave_spawner.road_builder


## Every tower on the map, formation towers included.
func all_towers() -> Array[Tower]:
	var towers: Array[Tower] = []
	for node in get_tree().get_nodes_in_group(Tower.GROUP):
		var tower := node as Tower
		if tower != null and not tower.is_queued_for_deletion():
			towers.append(tower)
	return towers


func earn_renown(amount: int) -> void:
	if amount == 0:
		return
	renown += amount
	_update_renown_label()
	renown_changed.emit(renown)


## Gives every settlement but the capital its kind, in turn, in order of
## position (lowest anchor cell first); then has the road builder redraw the
## labels.
func _assign_pools() -> void:
	var builder := road_builder()
	var towns: Array[MapSite] = []
	pools.clear()
	for site in builder.map.sites:
		site.kind_name = ""
		if site.is_settlement() and not site.is_capital():
			towns.append(site)
	towns.sort_custom(func(a: MapSite, b: MapSite) -> bool:
		var p := a.anchor()
		var q := b.anchor()
		return p.x < q.x or (p.x == q.x and p.y < q.y))
	if not settlement_pools.is_empty():
		var places := towns.map(func(town: MapSite) -> Vector2i: return town.anchor())
		var first := posmod(hash(places), settlement_pools.size())
		for i in towns.size():
			var pool := settlement_pools[(first + i) % settlement_pools.size()]
			pools[towns[i].index] = pool
			towns[i].kind_name = pool.display_name if pool != null else ""
	pools_assigned.emit()
	if builder.is_node_ready():
		builder.refresh()


func _on_tower_added(tower: Tower) -> void:
	for reward in active:
		reward.on_tower_added(tower)


## Placeholder UI: renown under the gold.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RewardUI"
	add_child(layer)
	_renown_label = Label.new()
	_renown_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_renown_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_renown_label.position.y += 24
	layer.add_child(_renown_label)
	_update_renown_label()


func _update_renown_label() -> void:
	if _renown_label != null:
		_renown_label.text = "%s %d" % [currency_name, renown]
