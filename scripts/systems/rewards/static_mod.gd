class_name StaticMod
extends TowerMod

@export var charge_seconds: float = 4.0
## Of the bolt's damage, to each charged enemy it didn't strike itself.
@export_range(0.0, 1.0, 0.05) var share: float = 0.2


func on_lightning(tower: Tower, struck: Array[Enemy], power: float) -> Array[Enemy]:
	var others: Array[Enemy] = []
	for enemy in Enemy.all():
		if enemy.is_charged() and not struck.has(enemy):
			others.append(enemy)
	for enemy in others:
		enemy.take_damage(power * share, tower.damage_type, true, tower.tally)
	for enemy in struck:
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.charge(charge_seconds)
	return others
