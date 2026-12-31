class_name TollGate
extends RewardEffect

@export var gold: int = 1
@export var color: Color = Color(1.0, 0.85, 0.35)

var _paid: Dictionary[Array, bool] = {}


func _ready() -> void:
	system.wave_spawner.wave_finished.connect(func(_wave: int) -> void: _paid.clear())


func _physics_process(_delta: float) -> void:
	var spawner := system.wave_spawner
	if not spawner.running or spawner.treasury == null:
		return
	var map := system.road_builder().map
	var held := system.road_builder().network.captured
	for enemy in Enemy.all():
		var index: int = map.site_cells.get(enemy.cell, -1)
		if index < 0 or enemy.flying or not held.has(index) or map.sites[index].is_capital():
			continue
		var key := [enemy.get_instance_id(), index]
		if _paid.has(key):
			continue
		_paid[key] = true
		spawner.treasury.earn(gold)
		FloatingText.pop(self, "+%d" % gold, enemy.aim_point(), color, map.grid.hex_size)
