class_name CapitalSupply
extends Resource

## Troops it sends to the garrison.
@export var troops: Array[WaveGroup] = []
## Armour every defender wears, at wave 1. It grows like their health.
@export var armour: float = 0.0
## A shield for every defender, at wave 1. It grows like their health.
@export var shield: float = 0.0
