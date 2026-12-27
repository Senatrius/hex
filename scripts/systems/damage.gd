class_name Damage
extends RefCounted
## Kinds of damage, and how an enemy's weakness and resistance change it
## (see Enemy.take_damage()). Kept to a few kinds grouped by feel, so every
## tower has a reason to exist without a type chart to memorise.

enum Type {
	## Neither weak nor strong against anything (dragging under, falls).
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

## A tower loses this share of its damage for every level it is below the enemy
## it hurts (see Enemy.level), but never more than MOST_LEVEL_LOSS.
const LEVEL_LOSS := 0.05
const MOST_LEVEL_LOSS := 0.5
## The level of what enemy levels are no defence against.
const ANY_LEVEL := 1_000_000


## How a hit from a tower of `tower_level` is multiplied against an enemy of
## `enemy_level`.
static func level_factor(tower_level: int, enemy_level: int) -> float:
	return 1.0 - minf(maxi(enemy_level - tower_level, 0) * LEVEL_LOSS, MOST_LEVEL_LOSS)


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
