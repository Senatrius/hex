class_name NetMod
extends TowerMod
## Changes what nets do. A NetTower looks for these among its mods.

## Seconds a net stays on the road where it landed, catching whoever walks in.
@export_range(0.0, 30.0, 0.5) var lie_seconds: float = 0.0
## What it looks like meanwhile: its root must be a LyingNet.
@export var lying_scene: PackedScene
## Everyone in a net takes this share of its damage again for each of the
## others in it, counting up to `most_caught`.
@export_range(0.0, 3.0, 0.1) var crowd_share: float = 0.0
@export_range(1, 30) var most_caught: int = 10
