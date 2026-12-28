class_name EnemyKind
extends Resource
## A kind of enemy as the wave generator sees it (see WavePlan): its scene
## (stats, defences and look live on the scene's Enemy root), what it costs
## out of a wave's threat budget, and how it comes and goes over the waves.
## One .tres per kind in resources/enemies/.

@export var display_name: String = "Grunt"
@export var scene: PackedScene
## White, for the waves shown ahead (see WaveMeter).
@export var icon: Texture2D
## What one costs out of a wave's threat budget: about how much trouble it is
## next to a grunt (1).
@export var threat: float = 1.0
## The earliest wave the generator sends it in (set pieces can bring it
## sooner).
@export_range(1, 1000) var first_wave: int = 1
## Once it shows up, the chance it comes again next wave: high for the bulk
## of a wave (it comes in stretches), low for surprises (one-offs).
@export_range(0.0, 1.0, 0.05) var stickiness: float = 0.7
## While it isn't coming, the chance it starts coming in the next wave.
@export_range(0.0, 1.0, 0.05) var start_chance: float = 0.3
## How many walk together (see WaveSquads).
@export_range(1, 12) var squad_size: int = 4
## Walks inside another kind's squad instead of one of its own, for kinds that
## look after others.
@export var escort: bool = false
## An escort that keeps to the bosses: it walks round them, on the same road,
## and like them it doesn't get more numerous with more open ends. Without a
## boss in the wave it is an escort like any other.
@export var guards_bosses: bool = false
## An escort walks as fast as the squad it is in, slower or faster than on its
## own, but never faster than this (in cells per second; a grunt does 1): it
## keeps up with grunts, and runners leave it behind.
@export_range(0.1, 5.0, 0.05) var escort_top_speed: float = 1.0


## A stat of the enemy its scene makes (an Enemy property, such as weakness),
## read from the scene without making one.
func stat(property: StringName) -> Variant:
	return stat_of(scene, property)


## The same for any enemy scene.
static func stat_of(packed: PackedScene, property: StringName) -> Variant:
	var state := packed.get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == property:
			return state.get_node_property_value(0, i)
	var script: Script = null
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == &"script":
			script = state.get_node_property_value(0, i)
	return script.get_property_default_value(property) if script != null else null


## "flies, weak to pierce, armour 2" or "" for its defences and gifts, with the
## numbers of `balance`.
func defences(balance: GameBalance) -> String:
	var stat := func(property: StringName) -> Variant: return balance.stat_of(scene, property)
	var parts: PackedStringArray = []
	if stat.call(&"flying"):
		parts.append("flies")
	var weak := Damage.name_of(stat.call(&"weakness"))
	if not weak.is_empty():
		parts.append("weak to " + weak)
	var strong := Damage.name_of(stat.call(&"resistance"))
	if not strong.is_empty():
		parts.append("resists " + strong)
	var armour: float = stat.call(&"armour")
	if armour > 0.0:
		parts.append("armour %s" % (str(roundi(armour)) if is_equal_approx(armour, roundf(armour))
				else str(snappedf(armour, 0.1))))
	var shield: float = stat.call(&"shield")
	if shield > 0.0:
		parts.append("shield %d" % roundi(shield))
	if stat.call(&"bubble") > 0.0:
		parts.append("bubble %d covers others, lightning overloads it" % roundi(stat.call(&"bubble")))
	if stat.call(&"momentum_per_cell") > 0.0:
		parts.append("speeds up on straight road")
	if stat.call(&"heal_per_second") > 0.0:
		parts.append("heals others")
	if stat.call(&"draws_fire"):
		parts.append("draws the fire of every tower in reach")
	if stat.call(&"cargo_count") > 0:
		parts.append("drops %d when killed" % stat.call(&"cargo_count"))
	if stat.call(&"siege_damage") > 1.0:
		parts.append("breaks barricades")
	if stat.call(&"coat_factor") < 1.0:
		parts.append("hard to glue or freeze")
	if stat.call(&"cuts_nets"):
		parts.append("cuts nets")
	if stat.call(&"climb_speed") >= 0.99 and not stat.call(&"flying"):
		parts.append("climbs fast")
	return ", ".join(parts)
