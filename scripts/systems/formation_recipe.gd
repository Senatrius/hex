class_name FormationRecipe
extends Resource
## A shape of towers (and road or water cells) that combine into one stronger
## tower. The core stands at offset (0, 0); when the shape is complete, the
## core is replaced by `result_scene` and every other tower in it goes dormant
## and feeds it.

@export var display_name: String = "Formation"
@export_multiline var description: String = ""
## The kind of tower that must stand on the core cell.
@export var core_scene: PackedScene
## What the core becomes. A tower scene that is not in the build list.
@export var result_scene: PackedScene
## Every other cell of the shape, relative to the core.
@export var slots: Array[FormationSlot] = []
