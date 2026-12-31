class_name RewardPool
extends Resource

@export var display_name: String = "Settlement"
## Stands on its square, in world units, facing -Z. None: the settlement's own.
@export var landmark: PackedScene
@export var buildings: Array[Building] = []
## What it gives the capital's garrison until it is captured.
@export var supply: CapitalSupply
