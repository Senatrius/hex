class_name FormationRecipe
extends Resource
## A shape of towers (and road or water cells) that do something together. The
## core stands at offset (0, 0). Once the shape is complete the
## player can form it into a structure: every tower keeps working, and
## `link_scene` adds what they do together.

@export var display_name: String = "Formation"
## Its layout and what it does, for those who don't have it yet.
@export_multiline var description: String = ""
## Only what it does, for when the towers stand already.
@export_multiline var effect_text: String = ""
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
