class_name Blizzard
extends IslandEvent
## Snow blows over the island: towers that shoot far reach less far, and cold
## liquids cover enemies faster. Flamethrowers don't mind it and keep the towers
## round them warm, and so does whatever is in SHELTERS (a Hearth).

const SOURCE := &"blizzard"
## Nodes with keeps_warm(hex: Vector2i) -> bool.
const SHELTERS := &"blizzard_shelters"

@export_category("Rule")
## Towers that reach at least this many hexes shoot less far...
@export_range(2, 8) var far_reach: int = 3
## ...by this many.
@export_range(1, 4) var reach_lost: int = 1
## What the flow of a cold liquid (Liquid.is_cold) is multiplied by.
@export_range(1.0, 5.0, 0.05) var cold_flow: float = 1.5
## Hexes round a flamethrower that stay warm.
@export_range(0, 4) var fire_warms: int = 1

@export_category("Look")
## Over the whole screen, under the UI. Its material has a `strength`.
@export var whiteout: CanvasItem
## Seconds until it is at its worst, and until it is over.
@export_range(0.1, 10.0, 0.1) var fade_seconds: float = 3.0

var _shorter: Array[StatChange] = []
var _colder: Array[StatChange] = []
var _nothing: Array[StatChange] = []
var _strength := 0.0


func _ready() -> void:
	_shorter = [_change(&"extra_reach", StatChange.Op.ADD, -reach_lost)]
	_colder = [_change(&"flow", StatChange.Op.MULTIPLY, cold_flow)]
	whiteout.visible = false
	var builder := events.tower_builder
	builder.add_note_source(SOURCE, note_for)
	# Whatever can change who is warm, or who reaches far.
	for change: Signal in [builder.tower_built, builder.tower_sold, builder.tower_levelled,
			events.reward_system.reward_started, events.reward_system.reward_stopped]:
		change.connect(func(_what: Object) -> void: _refresh())
	builder.road_builder.road_changed.connect(_refresh)


func _start(at_once: bool) -> void:
	events.tower_builder.add_changes_source(SOURCE, changes_at)
	get_tree().call_group(Weather.GROUP, &"set_storm", true)
	if at_once:
		_strength = 1.0


func _stop() -> void:
	events.tower_builder.remove_changes_source(SOURCE)
	get_tree().call_group(Weather.GROUP, &"set_storm", false)


## What it does to `tower` standing on `hex`.
func changes_at(tower: Tower, hex: Vector2i) -> Array[StatChange]:
	if _is_cold(tower):
		return _colder
	return _shorter if _reaches_far(tower) and not is_warm(tower, hex) else _nothing


## Whether the blizzard doesn't bother `tower` on `hex`.
func is_warm(tower: Tower, hex: Vector2i) -> bool:
	if tower is FlameTower:
		return true
	var towers := events.tower_builder.towers
	for other in towers:
		if towers[other] is FlameTower and HexGrid.distance(other, hex) <= fire_warms:
			return true
	return get_tree().get_nodes_in_group(SHELTERS).any(
			func(shelter: Node) -> bool: return shelter.keeps_warm(hex))


## For the placing hint and the selected tower's text.
func note_for(tower: Tower, hex: Vector2i) -> String:
	if not is_on and not events.is_coming():
		return ""
	var when := "Blizzard" if is_on else "Blizzard next wave"
	if _is_cold(tower):
		return "%s: it covers enemies %d%% faster." % [when, roundi((cold_flow - 1.0) * 100.0)]
	if tower is FlameTower:
		return "%s: it keeps the towers next to it warm." % when
	if not _reaches_far(tower):
		return ""
	if is_warm(tower, hex):
		return "%s: warm here, it keeps its reach." % when
	return "%s: reach -%d here." % [when, reach_lost]


func _is_cold(tower: Tower) -> bool:
	var sprayer := tower as SprayerTower
	return sprayer != null and sprayer.liquid != null and sprayer.liquid.is_cold


## By the reach it has without the blizzard.
func _reaches_far(tower: Tower) -> bool:
	var reaching := tower.reach_pattern()
	if reaching == null:
		return false
	return reaching.reach + (reach_lost if tower.has_outside_changes(SOURCE) else 0) >= far_reach


func _refresh() -> void:
	if is_on:
		events.tower_builder.refresh_changes(SOURCE)


func _process(delta: float) -> void:
	_strength = move_toward(_strength, 1.0 if is_on else 0.0, GameSpeed.real_seconds(delta) / fade_seconds)
	var camera := get_viewport().get_camera_3d() as RtsCamera
	var shown := _strength * (1.0 - camera.map_blend if camera != null else 1.0)
	whiteout.visible = shown > 0.0
	(whiteout.material as ShaderMaterial).set_shader_parameter(&"strength", shown)


static func _change(property: StringName, op: StatChange.Op, amount: float) -> StatChange:
	var change := StatChange.new()
	change.property = property
	change.op = op
	change.amount = amount
	return change
