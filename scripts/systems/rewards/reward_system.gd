class_name RewardSystem
extends Node
## Rewards for capturing settlements. Every settlement but the capital is one
## of a few kinds (a Forge, a Mill...), each a RewardPool, shown on the map
## before it is besieged. A capture always pays renown (meta currency, kept
## between islands once there is a voyage). Then the game pauses and offers a
## few of the settlement's rewards not taken yet on this island; the player
## picks one, which lasts for the rest of the island, or turns them all down
## for extra renown (HexFeature.renown, renown_if_declined).
## The UI is a placeholder until there is a proper HUD.

signal renown_changed(renown: int)
signal offer_shown(site: MapSite, rewards: Array[Reward])
signal reward_taken(reward: Reward)
signal reward_declined(site: MapSite)

@export var wave_spawner: WaveSpawner
@export var tower_builder: TowerBuilder
## Formation towers get tower rewards too. Optional.
@export var formation_system: FormationSystem
## The kinds of settlement (resources/rewards/pools/). They are handed out in
## turn over the settlements in order of position, so every kind shows up once
## there are enough settlements, and each stays the same kind every time the
## map loads. The capital offers no rewards (capturing it ends the island). No
## preloaded default: rewards refer back to this script, and preloading them
## here would be a load cycle.
@export var settlement_pools: Array[RewardPool] = []
## Rewards offered per capture (fewer if the pool runs low).
@export_range(1, 5) var offer_size: int = 3
## What the meta currency is called on screen.
@export var currency_name: String = "Renown"
## Fixed seed for which rewards are offered, for testing. 0 differs every run.
@export var offer_seed: int = 0

## Meta currency earned so far.
var renown := 0
## Rewards taken on this island, in order. None is offered twice.
var taken: Array[Reward] = []
## The rewards on offer right now (empty when there is no offer).
var offer: Array[Reward] = []
## Each settlement's kind, by site index (see _assign_pools()).
var pools: Dictionary[int, RewardPool] = {}
## Effects running from rewards taken (see EffectReward).
var effects: Array[RewardEffect] = []

var _rng := RandomNumberGenerator.new()
## The captured settlement the offer is for.
var _offer_site: MapSite
var _renown_label: Label
var _panel: PanelContainer
var _title: Label
var _choices: VBoxContainer


func _ready() -> void:
	if offer_seed != 0:
		_rng.seed = offer_seed
	else:
		_rng.randomize()
	_build_ui()
	road_builder().map.sites_changed.connect(_assign_pools)
	_assign_pools()
	wave_spawner.siege_won.connect(_on_siege_won)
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


## Sets `effect` running for the rest of the island.
func add_effect(effect: RewardEffect) -> void:
	effect.system = self
	effects.append(effect)
	add_child(effect)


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


func is_offering() -> bool:
	return not offer.is_empty()


## Up to offer_size rewards from `pool` not taken yet, in random order.
func offer_for(pool: RewardPool) -> Array[Reward]:
	var left: Array[Reward] = []
	if pool == null:
		return left
	for reward in pool.rewards:
		if reward != null and not taken.has(reward) and not left.has(reward) \
				and reward.is_available(self):
			left.append(reward)
	# Fisher-Yates with our own generator, so offer_seed repeats offers.
	for i in range(left.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap := left[i]
		left[i] = left[j]
		left[j] = swap
	return left.slice(0, offer_size)


## Takes `reward` from the current offer.
func take(reward: Reward) -> void:
	if not offer.has(reward):
		return
	taken.append(reward)
	reward.on_taken(self)
	_close_offer()
	reward_taken.emit(reward)


## Turns the current offer down for the settlement's extra renown.
func decline() -> void:
	if not is_offering():
		return
	var site := _offer_site
	earn_renown(site.feature.renown_if_declined)
	_close_offer()
	reward_declined.emit(site)


func earn_renown(amount: int) -> void:
	if amount == 0:
		return
	renown += amount
	_update_renown_label()
	renown_changed.emit(renown)


func _on_siege_won(site: MapSite) -> void:
	earn_renown(site.feature.renown)
	var rewards := offer_for(pool_of(site))
	if rewards.is_empty():
		return
	offer = rewards
	_offer_site = site
	_show_offer()
	offer_shown.emit(site, rewards)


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
		for i in towns.size():
			var pool := settlement_pools[i % settlement_pools.size()]
			pools[towns[i].index] = pool
			towns[i].kind_name = pool.display_name if pool != null else ""
	if builder.is_node_ready():
		builder.refresh()


func _on_tower_added(tower: Tower) -> void:
	for reward in taken:
		reward.on_tower_added(tower)


func _close_offer() -> void:
	offer.clear()
	_offer_site = null
	_panel.visible = false
	get_tree().paused = false


## Placeholder UI: renown under the gold, and a centred panel for offers. It
## keeps running while the game is paused for an offer.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RewardUI"
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	_renown_label = Label.new()
	_renown_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_renown_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_renown_label.position.y += 24
	layer.add_child(_renown_label)
	_update_renown_label()

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(centre)
	_panel = PanelContainer.new()
	_panel.visible = false
	centre.add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	box.add_child(_choices)


func _show_offer() -> void:
	var pool := pool_of(_offer_site)
	_title.text = "%s captured! Choose a reward for the rest of the island." % pool.display_name
	for child in _choices.get_children():
		child.queue_free()
	for reward in offer:
		var button := Button.new()
		button.text = "%s\n%s" % [reward.display_name, reward.description]
		button.custom_minimum_size = Vector2(420, 64)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(take.bind(reward))
		_choices.add_child(button)
	var decline_button := Button.new()
	decline_button.text = "Turn it down: +%d %s" % [_offer_site.feature.renown_if_declined, currency_name.to_lower()]
	decline_button.focus_mode = Control.FOCUS_NONE
	decline_button.pressed.connect(decline)
	_choices.add_child(decline_button)
	_panel.visible = true
	get_tree().paused = true


func _update_renown_label() -> void:
	if _renown_label != null:
		_renown_label.text = "%s %d" % [currency_name, renown]
