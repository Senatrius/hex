class_name RoadWorkKind
extends Resource
## One kind of road work: a special piece from a chest, put onto road that is
## already laid (see RoadWorks). One .tres per kind in resources/road_works/.

@export var display_name: String = "Road work"
## What it does, for the player.
@export_multiline var description: String = ""
## White shape for its token on the strategy map and its card.
@export var map_icon: Texture2D
## Its root is a RoadWork.
@export var scene: PackedScene
## The towers it is for. Chests only offer it when the player has one of them
## to build. Empty: it helps every tower.
@export var towers: Array[PackedScene] = []
