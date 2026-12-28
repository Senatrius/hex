class_name WavePlan
extends RefCounted
## Makes an island's waves from its WaveProfile, in order, each from a threat
## budget spent on the kinds coming that wave.
##
## Which kinds come has a memory: each kind is on or off. A kind that came
## last wave comes again with its stickiness (grunts run for stretches, a
## surprise kind is a one-off); one that didn't starts with its start chance,
## from its first wave on. At most max_kinds come at once; if none would, the
## profile's first kind does. Every boss_every-th generated wave also brings the
## profile's boss, the rest of it a little smaller. Hand-made waves (set pieces) replace generated
## ones, and the kinds in them count as having come. Everything is seeded per
## wave from the profile's seed, so the same island always gets the same waves
## and later waves can be shown ahead.

var profile: WaveProfile
## Groups of each wave made so far, wave 1 first.
var _waves: Array = []
## Kinds that came in the last wave made.
var _on: Array[EnemyKind] = []


func _init(p_profile: WaveProfile) -> void:
	profile = p_profile


## The enemies of wave `wave` (from 1), before the branching extra.
func wave(number: int) -> Array[WaveGroup]:
	while _waves.size() < number:
		_waves.append(_make(_waves.size() + 1))
	var groups: Array[WaveGroup] = []
	groups.assign(_waves[number - 1])
	return groups


## How many enemies wave `number` has, before the branching extra.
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
	# An equal share of the budget each; what's left buys the cheapest.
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
		# Last, behind its escort.
		groups.append(_group(profile.boss_kind, bosses))
	if guards > 0:
		groups.append(_group(profile.guard_kind, guards))
	return groups


static func _group(kind: EnemyKind, count: int) -> WaveGroup:
	var group := WaveGroup.new()
	group.kind = kind
	group.count = count
	return group
