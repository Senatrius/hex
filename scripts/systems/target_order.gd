class_name TargetOrder
extends RefCounted

enum Rule {
	FIRST,
	LAST,
	CLOSEST,
	STRONGEST,
	WEAKEST,
	HEALERS,
	SHIELDS,
	FLIERS,
}


static func name_of(rule: Rule) -> String:
	return (Rule.keys()[rule] as String).capitalize()


static func comes_first(rule: Rule, a: Enemy, b: Enemy, from: Vector3) -> bool:
	if rule == Rule.LAST:
		return a.remaining_distance() > b.remaining_distance()
	var p := _score(rule, a, from)
	var q := _score(rule, b, from)
	if not is_equal_approx(p, q):
		return p > q
	return a.remaining_distance() < b.remaining_distance()


static func _score(rule: Rule, enemy: Enemy, from: Vector3) -> float:
	match rule:
		Rule.CLOSEST:
			return -from.distance_squared_to(enemy.global_position)
		Rule.STRONGEST:
			return enemy.health + enemy.shield_left()
		Rule.WEAKEST:
			return -enemy.health - enemy.shield_left()
		Rule.HEALERS:
			return 1.0 if enemy.heal_per_second > 0.0 else 0.0
		Rule.SHIELDS:
			if enemy.bubble_left() > 0.0:
				return 2.0
			return 1.0 if enemy.shield_left() > 0.0 else 0.0
		Rule.FLIERS:
			return 1.0 if enemy.flying else 0.0
	return 0.0
