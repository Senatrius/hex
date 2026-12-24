class_name BountyBoard
extends RewardEffect
## More of the big enemies in every wave, and they pay more: a gamble that
## pays off with towers that can take them.

## The kinds it brings more of, besides the bosses.
@export var kinds: Array[EnemyKind] = []
## Threat of the extra ones, as a share of the wave's budget (at least one of
## each kind comes).
@export_range(0.0, 2.0, 0.05) var budget_share: float = 0.3
## Bosses added to waves that already bring one.
@export var extra_bosses: int = 1
## What their bounty is multiplied by, the usual ones' included.
@export var pay_factor: int = 2


func _ready() -> void:
	system.wave_spawner.extra_groups.append(_extra)
	system.wave_spawner.enemy_spawned.connect(_raise_bounty)
	system.wave_spawner.refresh_preview()


func stop() -> void:
	system.wave_spawner.extra_groups.erase(_extra)
	system.wave_spawner.refresh_preview()


func _extra(number: int) -> Array[WaveGroup]:
	var groups: Array[WaveGroup] = []
	var spawner := system.wave_spawner
	if spawner.profile == null:
		return groups
	for kind in kinds:
		var threat := spawner.profile.budget(number) * budget_share / kinds.size()
		groups.append(_group(kind, maxi(floori(threat / maxf(kind.threat, 0.01)), 1)))
	var boss := spawner.profile.boss_kind
	if boss != null and extra_bosses > 0 and spawner.plan().wave(number).any(
			func(group: WaveGroup) -> bool: return group.kind == boss):
		groups.append(_group(boss, extra_bosses))
	return groups


static func _group(kind: EnemyKind, count: int) -> WaveGroup:
	var group := WaveGroup.new()
	group.kind = kind
	group.count = count
	return group


func _raise_bounty(enemy: Enemy) -> void:
	if enemy.boss or kinds.any(func(kind: EnemyKind) -> bool:
			return kind.scene.resource_path == enemy.scene_file_path):
		enemy.bounty *= pay_factor
