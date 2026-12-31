class_name Damage
extends RefCounted

enum Type {
	NONE,
	PIERCE,
	CRUSH,
	FIRE,
	SHOCK,
}

const WEAK_FACTOR := 1.5
const RESIST_FACTOR := 0.5
const ARMOUR_FLOOR := 0.05

const LEVEL_LOSS := 0.05
const MOST_LEVEL_LOSS := 0.5
const ANY_LEVEL := 1_000_000


static func level_factor(tower_level: int, enemy_level: int) -> float:
	return 1.0 - minf(maxi(enemy_level - tower_level, 0) * LEVEL_LOSS, MOST_LEVEL_LOSS)


static func factor(type: Type, weakness: Type, resistance: Type) -> float:
	if type == Type.NONE:
		return 1.0
	if type == weakness:
		return WEAK_FACTOR
	if type == resistance:
		return RESIST_FACTOR
	return 1.0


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
