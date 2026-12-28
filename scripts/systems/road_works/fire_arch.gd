class_name FireArch
extends RoadWork
## An arch over the road that flamethrowers near it keep burning: whoever walks
## under it while one stands there catches fire, and so do those round them.

## Hexes from which a flamethrower keeps it burning.
@export_range(1, 8) var fed_within: int = 3
## How hot it burns, as a share of the best of them's damage per second, and
## for how long.
@export_range(0.0, 2.0, 0.05) var heat_share: float = 0.5
@export var burn_seconds: float = 5.0
## Shown while it burns.
@export var fire: Node3D

const LOOK_AGAIN := 0.5

var _feeder: FlameTower
var _wait := 0.0


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 or not is_instance_valid(_feeder):
		_wait = LOOK_AGAIN
		_feeder = _find_feeder()
		fire.visible = _feeder != null
	if _feeder != null:
		super(delta)


func _find_feeder() -> FlameTower:
	var best: FlameTower = null
	for tower: Tower in system.tower_builder.towers.values():
		var flames := tower as FlameTower
		if flames != null and not flames.is_out() and HexGrid.distance(flames.cell, hex) <= fed_within \
				and (best == null or flames.flame_dps() > best.flame_dps()):
			best = flames
	return best


func _meet(enemy: Enemy) -> bool:
	enemy.ignite(_feeder.flame_dps() * heat_share * enemy.level_factor(_feeder.tally), burn_seconds,
			true, _feeder.tally)
	return true
