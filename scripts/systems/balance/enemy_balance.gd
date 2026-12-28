class_name EnemyBalance
extends UnitBalance
## The numbers of a kind of enemy, as it is in wave 1 of an island of
## difficulty 1. Which waves it comes in is up to its EnemyKind.

@export var health: float = 10.0
## Cells per second.
@export var speed: float = 1.0
## Gold for killing it.
@export var bounty: int = 1
## Camp health it takes when it gets through.
@export var camp_damage: int = 1
## Taken off every hit. It doesn't grow with the waves.
@export var armour: float = 0.0
@export var shield: float = 0.0


func stats() -> Dictionary[StringName, float]:
	var all: Dictionary[StringName, float] = {
		&"max_health": health,
		&"speed": speed,
		&"bounty": bounty,
		&"camp_damage": camp_damage,
		&"armour": armour,
		&"shield": shield,
	}
	all.merge(other, true)
	return all
