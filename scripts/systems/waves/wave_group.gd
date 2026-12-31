class_name WaveGroup
extends Resource

@export var kind: EnemyKind
@export_range(1, 1000) var count: int = 1


static func add(groups: Array[WaveGroup], more: WaveGroup) -> void:
	for group in groups:
		if group.kind == more.kind:
			group.count += more.count
			return
	groups.append(more.times(1.0))


func times(factor: float) -> WaveGroup:
	var group := WaveGroup.new()
	group.kind = kind
	group.count = maxi(roundi(count * factor), 1)
	return group
