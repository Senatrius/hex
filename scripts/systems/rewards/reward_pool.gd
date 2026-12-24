class_name RewardPool
extends Resource
## A kind of settlement, such as a Forge, and the buildings it can add once
## captured. Shown on the settlement from the start, so the player can plan
## which one to go for.

@export var display_name: String = "Settlement"
@export var buildings: Array[Building] = []
## What it gives the capital's garrison until it is captured.
@export var supply: CapitalSupply
