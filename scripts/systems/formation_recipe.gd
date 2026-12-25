class_name FormationRecipe
extends Resource
## A shape of towers (and road or water cells) that combine. The core stands at
## offset (0, 0). When the shape is complete, depending on `mode`, either the
## core is replaced by `result_scene` and every other tower in it goes dormant
## and feeds it (MERGE), or every tower keeps working and `link_scene` adds
## something they do together (LINK, a combo such as Ninepins).

enum Mode {
	## The towers become one new tower (result_scene).
	MERGE,
	## The towers keep firing; a ComboEffect (link_scene) joins them.
	LINK,
}

@export var display_name: String = "Formation"
@export_multiline var description: String = ""
@export var mode: Mode = Mode.MERGE
## The kind of tower that must stand on the core cell.
@export var core_scene: PackedScene
## Which way the core must face, like FormationSlot.facing. -1: any way.
@export_range(-1, 5) var core_facing: int = -1
## MERGE: what the core becomes. A tower scene that is not in the build list.
@export var result_scene: PackedScene
## LINK: the combo, a scene whose root extends ComboEffect.
@export var link_scene: PackedScene
## Every other cell of the shape, relative to the core.
@export var slots: Array[FormationSlot] = []
## Every tower in it must be at least this level to form it (towers feeding a
## merged formation don't level, so once formed it holds).
@export_range(1, 100) var min_member_level: int = 1
