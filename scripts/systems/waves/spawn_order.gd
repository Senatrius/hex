class_name SpawnOrder
extends RefCounted

var kind: EnemyKind
var raider := false


func _init(p_kind: EnemyKind = null, p_raider: bool = false) -> void:
	kind = p_kind
	raider = p_raider


func walks_with(other: SpawnOrder) -> bool:
	return kind == other.kind if not raider and not other.raider else raider == other.raider
