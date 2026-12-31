class_name Tutorial
extends Resource

@export var steps: Array[TutorialStep] = []
## Off: one after the other, from the first. On: each comes up when what it is
## about does (TutorialStep.cue), for islands the player may take on any way.
@export var by_cue: bool = false
