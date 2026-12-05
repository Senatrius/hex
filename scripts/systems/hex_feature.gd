@tool
class_name HexFeature
extends Resource
## Something scattered over the hexes it is painted on: trees for a forest,
## boulders for rocks. MapGenerator places the items; where they go depends only
## on the hex and the item's number, so repainting the map elsewhere never
## shuffles them.

## A feature can also make its hexes a site the road can connect to.
enum Site {
	## Scenery only.
	NONE,
	## A walled settlement. Connecting the road to it makes it hostile (enemies
	## come out of it too) until it is besieged and its garrison beaten; then
	## it is captured, pays `reward` gold after every wave, and roads can start
	## from it.
	SETTLEMENT,
	## A treasure: pays `reward` gold once, the first time the road connects.
	TREASURE,
}

@export var display_name: String = "Feature"
## Painted hexes that touch form one site (see MapSite). Roads and towers
## can't be built on a site; an open end of the road pointing into it connects
## it and closes that end, so no more enemies spawn there.
@export var site: Site = Site.NONE
## Gold a site pays (see Site).
@export var reward: int = 0
## Settlements: defenders per hex in the garrison that comes out when it is
## besieged, so bigger settlements are harder (and pay more).
@export var garrison_per_cell: int = 5
## Settlements: the island's capital. Capturing it wins the island.
@export var capital: bool = false
## Settlements: meta currency (renown) for capturing it.
@export var renown: int = 2
## Settlements: extra renown for turning its reward down.
@export var renown_if_declined: int = 3
## One item. Made for a hex of size 1: it is scaled by hex_size. A material
## with vertex_color_use_as_albedo gets each item's colour variation.
@export var mesh: Mesh
## Items per hex.
@export_range(0, 64) var min_count: int = 3
@export_range(0, 64) var max_count: int = 6
## Item size, as a multiple of the mesh's size (times hex_size).
@export var min_scale: float = 0.8
@export var max_scale: float = 1.2
## Turns each item a random way around its up axis.
@export var random_turn: bool = true
## How far from the hex's centre items may stand, as a part of hex_size. They
## are always kept on the hex's own flat top.
@export_range(0.1, 1.0) var spread: float = 0.85
## How much each item's brightness may differ from the mesh's colour.
@export_range(0.0, 0.5) var color_variation: float = 0.15
