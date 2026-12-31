class_name Liquid
extends Resource

@export var display_name: String = "Water"

@export_group("Coat")
## Seconds until an enemy is covered where it lies on the road (a sprayer's
## burst covers at once).
@export_range(0.1, 20.0, 0.1) var fill_seconds: float = 0.5
## Big enemies are covered as easily as small ones.
@export var ignores_size: bool = false
## Speed of an enemy covered in it, as a share of normal. Half covered is half
## as slowed.
@export_range(0.05, 1.0, 0.05) var speed_factor: float = 0.55
## Another liquid may take its place at once. Otherwise the one that is on
## stays until it has worn off.
@export var washes_off: bool = false
## Sprayed more often in a Blizzard.
@export var is_cold: bool = false

@export_group("Stop")
## Seconds an enemy is stopped once it is covered (0 = never).
@export var stop_seconds: float = 0.0
## How covered it still is when it gets moving again.
@export_range(0.0, 1.0, 0.05) var left_after_stop: float = 0.3

@export_group("Reactions")
## Cells further lightning can jump to an enemy covered in it.
@export var lightning_leap: float = 0.0
## Lightning jumping to an enemy covered in it loses none of its strength.
@export var conducts: bool = false
## Any fire damage sets it alight: the fire lasts this long (0 = doesn't burn)
## and spreads to enemies on the same cell. The sprayer says how hot.
@export var burn_seconds: float = 0.0
## What crushing damage is multiplied by on an enemy covered in it (half
## covered is half the bonus).
@export var crush_factor: float = 1.0
## The share of its armour an enemy covered in it has left (half covered has
## lost half as much).
@export_range(0.0, 1.0, 0.05) var armour_factor: float = 1.0
## Eats at an enemy covered in it, by this many times the sprayer's damage per
## second (0 = doesn't).
@export_range(0.0, 10.0, 0.1) var corrosion: float = 0.0

@export_group("Look")
## The spray, the ground under it and the enemies covered in it.
@export var color: Color = Color(0.45, 0.72, 0.95)
## How strongly it colours an enemy it covers.
@export_range(0.0, 1.0, 0.05) var tint: float = 0.4
## Drawn round an enemy it has stopped (about one unit wide). Optional.
@export var stop_mesh: Mesh

const TINT_STEPS := 5
var _overlays: Array[StandardMaterial3D] = []


func overlay(share: float) -> StandardMaterial3D:
	if _overlays.is_empty():
		for step in TINT_STEPS:
			var material := StandardMaterial3D.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = Color(color, tint * (step + 1) / TINT_STEPS)
			material.roughness = 0.25
			_overlays.append(material)
	return _overlays[clampi(ceili(share * TINT_STEPS) - 1, 0, TINT_STEPS - 1)]


func summary() -> String:
	var parts: PackedStringArray = []
	if speed_factor < 1.0:
		parts.append("slows to %d%%" % roundi(speed_factor * 100.0))
	if stop_seconds > 0.0:
		parts.append("stops the covered for %s s" % str(snappedf(stop_seconds, 0.1)))
	if lightning_leap > 0.0:
		parts.append("lightning leaps further to them")
	if conducts:
		parts.append("and loses nothing")
	if burn_seconds > 0.0:
		parts.append("any fire sets it alight")
	if crush_factor > 1.0:
		parts.append("up to %s× crush damage" % str(snappedf(crush_factor, 0.1)))
	if corrosion > 0.0:
		parts.append("eats at whoever it covers")
	if armour_factor < 1.0:
		parts.append("and at their armour")
	return ", ".join(parts)
