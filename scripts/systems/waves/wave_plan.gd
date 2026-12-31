class_name WavePlan
extends RefCounted

var profile: WaveProfile
var _waves: Array = []
var _on: Array[EnemyKind] = []


func _init(p_profile: WaveProfile) -> void:
	profile = p_profile


func wave(number: int) -> Array[WaveGroup]:
	while _waves.size() < number:
		_waves.append(_make(_waves.size() + 1))
	var groups: Array[WaveGroup] = []
	groups.assign(_waves[number - 1])
	return groups


func count(number: int) -> int:
	var total := 0
	for group in wave(number):
		total += group.count
	return total


func _make(number: int) -> Array[WaveGroup]:
	var groups: Array[WaveGroup] = []
	var piece := profile.set_piece(number)
	if piece != null:
		_on.clear()
		for group in piece.groups:
			if group.kind != null and group.count > 0:
				groups.append(_group(group.kind, group.count))
				if not _on.has(group.kind):
					_on.append(group.kind)
		return groups
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([profile.wave_seed, number])
	var coming: Array[EnemyKind] = []
	for kind in profile.kinds:
		if kind == null or kind.first_wave > number:
			continue
		var chance := kind.stickiness if _on.has(kind) else kind.start_chance
		if rng.randf() < chance:
			coming.append(kind)
	while coming.size() > profile.max_kinds:
		coming.remove_at(rng.randi_range(0, coming.size() - 1))
	if coming.is_empty() and not profile.kinds.is_empty():
		coming.append(profile.kinds[0])
	_on = coming
	if coming.is_empty():
		return groups
	var budget := profile.budget(number)
	var bosses := profile.bosses(number)
	if bosses > 0:
		budget *= profile.boss_escort
	var guards := profile.guards(number)
	if guards > 0:
		budget = maxf(budget - guards * profile.guard_kind.threat, 0.0)
	var share := budget / coming.size()
	var spent := 0.0
	var cheapest := coming[0]
	for kind in coming:
		if kind.threat < cheapest.threat:
			cheapest = kind
		var n := floori(share / maxf(kind.threat, 0.01))
		if n == 0 and kind.threat <= budget - spent:
			n = 1
		if n > 0:
			groups.append(_group(kind, n))
			spent += n * kind.threat
	var extra := floori((budget - spent) / maxf(cheapest.threat, 0.01))
	if extra > 0:
		for group in groups:
			if group.kind == cheapest:
				group.count += extra
	if bosses > 0:
		groups.append(_group(profile.boss_kind, bosses))
	if guards > 0:
		groups.append(_group(profile.guard_kind, guards))
	return groups


static func _group(kind: EnemyKind, count: int) -> WaveGroup:
	var group := WaveGroup.new()
	group.kind = kind
	group.count = count
	return group
