class_name CapitalSupply
extends Resource
## What a kind of settlement gives the capital's garrison for as long as the
## enemy holds it (see CapitalDefence). With several settlements of the kind on
## the island, each gives an equal part.

## More troops, as a share of the capital's own.
@export_range(0.0, 5.0, 0.05) var troops_share: float = 0.0
## Armour every defender wears.
@export var armour: float = 0.0
## A shield for every defender.
@export var shield: float = 0.0
