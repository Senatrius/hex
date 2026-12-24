class_name SpawnOrder
extends RefCounted
## One enemy still to come this wave: what to make and who it walks with.

## None: the spawner's own enemy_scene.
var kind: EnemyKind
## Heads for a captured settlement first (see WaveSpawner's raiders).
var raider := false


func _init(p_kind: EnemyKind = null, p_raider: bool = false) -> void:
	kind = p_kind
	raider = p_raider


## Whether it walks in the same squads as `other`.
func walks_with(other: SpawnOrder) -> bool:
	return kind == other.kind if not raider and not other.raider else raider == other.raider
