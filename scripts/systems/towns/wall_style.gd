@tool
class_name WallStyle
extends Resource
## The wall round a kind of town. All meshes run along Z with +X outside and
## stand on y = 0, and are modelled at one scale: the whole set is sized evenly
## so `piece` is `height` tall, so nothing gets squashed. Any may be left out.

## Repeated along each side of the town. Its length is stretched a little, so a
## whole number of them fits.
@export var piece: Mesh
## Stands in for the pieces from detail_distance (in hexes) on.
@export var far_piece: Mesh
@export_range(0.0, 100.0, 0.5) var detail_distance: float = 10.0
## On every corner.
@export var post: Mesh
## Where a road comes in, instead of the pieces there.
@export var gate: Mesh
## Height of `piece`, as a part of hex_size.
@export_range(0.02, 1.0, 0.01) var height: float = 0.25


## What the meshes are scaled by, on a map with hexes of `hex_size`.
func scale_for(hex_size: float) -> float:
	var tall := piece.get_aabb().size.y if piece != null else 0.0
	return height * hex_size / tall if tall > 0.0 else 1.0
