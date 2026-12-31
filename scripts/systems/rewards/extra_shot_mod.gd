class_name ExtraShotMod
extends TowerMod

@export_range(1, 5) var extra: int = 1


func extra_targets() -> int:
	return extra
