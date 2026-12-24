class_name Damage
extends RefCounted
## Kinds of damage, and how an enemy's weakness and resistance change it
## (see Enemy.take_damage()). Kept to a few kinds grouped by feel, so every
## tower has a reason to exist without a type chart to memorise.

enum Type {
	## Neither weak nor strong against anything (mud's bog, dragging under).
	NONE,
	## Arrows, bolts, sniper shots, harpoons, spikes.
	PIERCE,
	## Shells, boulders, rollers, shrapnel.
	CRUSH,
	## The flamethrower and everything that burns.
	FIRE,
	## Chain lightning.
	SHOCK,
}

## Damage an enemy takes of the type it's weak to.
const WEAK_FACTOR := 1.5
## Damage an enemy takes of the type it resists.
const RESIST_FACTOR := 0.5
## Armour never takes a hit below this share of it (see Enemy.armour): next to
## nothing, but nobody is ever quite immune.
const ARMOUR_FLOOR := 0.05


## How `type` of damage is multiplied for an enemy weak to `weakness` and
## resisting `resistance`.
static func factor(type: Type, weakness: Type, resistance: Type) -> float:
	if type == Type.NONE:
		return 1.0
	if type == weakness:
		return WEAK_FACTOR
	if type == resistance:
		return RESIST_FACTOR
	return 1.0


## The type's name, for the UI ("" for NONE).
static func name_of(type: Type) -> String:
	match type:
		Type.PIERCE:
			return "pierce"
		Type.CRUSH:
			return "crush"
		Type.FIRE:
			return "fire"
		Type.SHOCK:
			return "shock"
	return ""
