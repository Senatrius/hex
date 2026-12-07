class_name WaveGroup
extends Resource
## Some enemies of one kind in a wave.

@export var kind: EnemyKind
@export_range(1, 1000) var count: int = 1
