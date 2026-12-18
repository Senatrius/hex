class_name EnemyRegionRule
extends RegionRule
## Changes enemies while they're on the region's ground (not on a bridge deck
## over it): wetland slows them, open ground could leave them exposed.

## Their speed there (0.75 = three quarters).
@export_range(0.05, 3.0, 0.05) var speed_factor: float = 1.0
## Damage they take there (1.2 = a fifth more).
@export_range(0.1, 3.0, 0.05) var damage_factor: float = 1.0
## Whether fliers feel it too.
@export var affects_fliers: bool = false
