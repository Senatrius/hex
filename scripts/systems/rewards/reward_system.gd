class_name RewardSystem
extends Node
## What capturing settlements gives. Every settlement but the capital is one of
## a few kinds (a Forge, a Workshop...), each a RewardPool, shown on the map
## before it is besieged. A captured settlement can add buildings (see
## SettlementGrowth), whose rewards run here for the whole island.

## Every settlement has its kind (see pool_of()).
signal pools_assigned
signal reward_started(reward: Reward)
signal reward_stopped(reward: Reward)

@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
## The kinds of settlement (resources/rewards/pools/). They are handed out in
## turn over the settlements in order of position, so every kind shows up once
## there are enough settlements. Which kind comes first depends on where the
## settlements are, so islands with few of them don't all miss the same one;
## on the same map it is always the same. The capital has none (capturing it ends the island). No preloaded
## default: rewards refer back to this script, and preloading them here would
## be a load cycle.
@export var settlement_pools: Array[RewardPool] = []

## Rewards switched on right now, in the order they were.
var active: Array[Reward] = []
## What every settlement can build on this island besides its kind's own
## (Island.buildings). Set by IslandScene.
var island_buildings: Array[Building] = []
## The numbers of what buildings do. Set by IslandScene.
var balance: GameBalance = GameBalance.usual()
## What the player hasn't unlocked yet (see Campaign). Set by IslandScene.
var locked_buildings: Array = []
## Each settlement's kind, by site index (see _assign_pools()).
var pools: Dictionary[int, RewardPool] = {}
## Effects running, by the reward that started each (see EffectReward).
var effects: Dictionary[Reward, RewardEffect] = {}


func _ready() -> void:
	road_builder().map.sites_changed.connect(_assign_pools)
	_assign_pools()
	if tower_builder != null:
		tower_builder.tower_built.connect(_on_tower_added)


## What kind of settlement `site` is, or null (the capital).
func pool_of(site: MapSite) -> RewardPool:
	return pools.get(site.index)


## What `site` can add once it is captured: what only this island has first.
func buildings_of(site: MapSite) -> Array[Building]:
	var pool := pool_of(site)
	if pool == null:
		return []
	return (island_buildings + pool.buildings).filter(
			func(building: Building) -> bool: return not locked_buildings.has(building))


## The towers `site` has something to build for, of those the player can build
## here and whose building doesn't stand yet, in the order they are built in.
func helped_towers(site: MapSite) -> Array[PackedScene]:
	var helped: Array[PackedScene] = []
	for building in buildings_of(site):
		if not active.has(building.reward) and building.reward.is_available(self):
			helped.append_array(building.reward.helped_towers())
	return tower_builder.tower_scenes.filter(func(scene: PackedScene) -> bool:
		return helped.has(scene) and tower_builder.is_available(scene))


## Tells every settlement what to show it helps with.
func _show_helped() -> void:
	for site in road_builder().map.sites:
		site.helps.clear()
		for scene in helped_towers(site):
			site.helps.append(EnemyKind.stat_of(scene, &"map_icon"))


## Switches `reward` on for the whole island.
func start(reward: Reward) -> void:
	if reward == null or active.has(reward):
		return
	active.append(reward)
	reward.on_started(self)
	_show_helped()
	reward_started.emit(reward)


## Switches `reward` off again.
func stop(reward: Reward) -> void:
	if not active.has(reward):
		return
	active.erase(reward)
	reward.on_stopped(self)
	_show_helped()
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


## Gives every settlement but the capital its kind, in turn, in order of
## position (lowest anchor cell first); then has the road builder redraw the
## labels.
func _assign_pools() -> void:
	var builder := road_builder()
	var towns: Array[MapSite] = []
	pools.clear()
	for site in builder.map.sites:
		site.kind_name = ""
		site.landmark = null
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
			towns[i].landmark = pool.landmark if pool != null else null
	_show_helped()
	builder.map.show_landmarks()
	pools_assigned.emit()
	if builder.is_node_ready():
		builder.refresh()


func _on_tower_added(tower: Tower) -> void:
	for reward in active:
		reward.on_tower_added(tower)
