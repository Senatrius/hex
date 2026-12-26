class_name BridgeRigging
extends RewardEffect
## Once a wave, each bridge drops everyone on it as soon as enough enemies are
## on it together. The fall kills, except bosses, which it hurts. The bridge is
## whole again at once. Fliers don't fall.

## Enemies that must be on a bridge together to set it off.
@export_range(1, 20) var enough: int = 3
## What the fall takes off a boss, as a share of its full health.
@export_range(0.0, 1.0, 0.05) var boss_share: float = 0.3
@export var color: Color = Color(1.0, 0.75, 0.45)

## Which bridge each deck cell is part of: a run of decks one after another.
var _bridges: Dictionary[RoadNetwork.Cell, int] = {}
## Bridges that went off this wave.
var _used: Dictionary[int, bool] = {}


func _ready() -> void:
	system.wave_spawner.wave_started.connect(func(_wave: int) -> void: _find_bridges())
	_find_bridges()


func _find_bridges() -> void:
	_bridges.clear()
	_used.clear()
	var road := system.road_builder().network
	if road == null:
		return
	var count := 0
	# Each cell comes after the one it was built onto.
	for cell in road.nodes():
		if not cell.deck:
			continue
		if _bridges.has(cell.previous):
			_bridges[cell] = _bridges[cell.previous]
		else:
			_bridges[cell] = count
			count += 1


func _physics_process(_delta: float) -> void:
	if _bridges.is_empty() or not system.wave_spawner.running:
		return
	var road := system.road_builder().network
	var on_bridge: Dictionary[int, Array] = {}
	for enemy in enemies():
		if enemy.flying or not enemy.on_deck():
			continue
		var bridge: int = _bridges.get(road.get_deck(enemy.cell), -1)
		if bridge >= 0 and not _used.has(bridge):
			on_bridge.get_or_add(bridge, []).append(enemy)
	for bridge in on_bridge:
		if on_bridge[bridge].size() >= enough:
			_used[bridge] = true
			_drop(on_bridge[bridge])


func _drop(falling: Array) -> void:
	var hex_size := system.road_builder().map.grid.hex_size
	FloatingText.pop(self, "Bridge dropped!", (falling[0] as Enemy).aim_point(), color, hex_size, 1.6)
	for enemy: Enemy in falling:
		if enemy.boss:
			enemy.take_damage(enemy.max_health * boss_share, Damage.Type.NONE, false)
		else:
			enemy.kill()
