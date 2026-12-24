class_name WaveSquads
extends RefCounted
## Turns a spawn point's enemies into squads: each a few of one kind, close
## together, so area damage has something to hit. Kinds that support others
## (EnemyKind.escort) join another kind's squad instead of making their own.
## Every kind still comes through the whole wave, as in the order given.


## The squads for `orders`, in the order they come. `default_size` is for
## enemies without a size of their own (raiders, kindless enemies).
static func form(orders: Array[SpawnOrder], default_size: int) -> Array[Array]:
	var groups: Array[Array] = []  # places in `orders`, per kind
	var escorts: Array[int] = []
	for i in orders.size():
		if _is_escort(orders[i]):
			escorts.append(i)
			continue
		var found := false
		for group in groups:
			if orders[group[0]].walks_with(orders[i]):
				group.append(i)
				found = true
				break
		if not found:
			groups.append([i])
	var squads: Array[Array] = []
	for group in groups:
		var size := _squad_size(orders[group[0]], default_size)
		var count := ceili(group.size() / float(size))
		# As even as can be: 5 in fours are 3 and 2, not 4 and a straggler.
		for n in count:
			@warning_ignore("integer_division")
			squads.append(group.slice(group.size() * n / count, group.size() * (n + 1) / count))
	squads.sort_custom(func(a: Array, b: Array) -> bool:
		var place_a := _place(a)
		var place_b := _place(b)
		return place_a < place_b if place_a != place_b else a[0] < b[0])
	if squads.is_empty():
		# Nobody to escort.
		for i in escorts:
			squads.append([i])
	else:
		for n in escorts.size():
			# Spread over the wave, in the middle of their squad.
			var squad: Array = squads[mini(floori((n + 0.5) * squads.size() / escorts.size()),
					squads.size() - 1)]
			@warning_ignore("integer_division")
			squad.insert(squad.size() / 2, escorts[n])
	var result: Array[Array] = []
	for squad in squads:
		result.append(squad.map(func(i: int) -> SpawnOrder: return orders[i]))
	return result


static func _is_escort(order: SpawnOrder) -> bool:
	return not order.raider and order.kind != null and order.kind.escort


static func _squad_size(order: SpawnOrder, default_size: int) -> int:
	var size := default_size if order.raider or order.kind == null else order.kind.squad_size
	return maxi(size, 1)


## Where in the wave a squad belongs: the average place of its members.
static func _place(squad: Array) -> float:
	var total := 0.0
	for i: int in squad:
		total += i
	return total / squad.size()
