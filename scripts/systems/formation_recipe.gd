class_name FormationRecipe
extends Resource
## A shape of towers (and road or water cells) that do something together. The
## core stands at offset (0, 0). While the shape is complete every tower keeps
## working, and `link_scene` adds what they do together.

@export var display_name: String = "Formation"
@export_multiline var description: String = ""
## The kind of tower that must stand on the core cell.
@export var core_scene: PackedScene
## Which way the core must face, like FormationSlot.facing. -1: any way.
@export_range(-1, 5) var core_facing: int = -1
## The combo: a scene whose root extends ComboEffect.
@export var link_scene: PackedScene
## Every other cell of the shape, relative to the core.
@export var slots: Array[FormationSlot] = []
## Every tower in it must be at least this level to form it.
@export_range(1, 100) var min_member_level: int = 1
## Whether ribbons join its towers (off for combos that join them visibly).
@export var show_ribbons: bool = true
