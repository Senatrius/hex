class_name BuiltIsland
extends Island
## An island to try out a map from the map builder on, with every tower there
## is. Leaving it leads back to the builder. It earns nothing.

const ID := &"map_builder"


func _init(draft: MapDraft = null, p_land: Biome = null, p_waves: WaveProfile = null) -> void:
	if draft == null:
		return
	id = ID
	display_name = draft.title
	# A copy: towns grow and the draft must stay as painted.
	map_data = draft.data.copy()
	p_land.give_to(self)
	waves = p_waves
	towers = Campaign.current().all_towers()
	for goal: IslandGoal in [CapitalGoal.new(), SettlementsGoal.new(), ChestsGoal.new()]:
		goal.id = goal.get_script().get_global_name()
		goal.renown = 0
		goals.append(goal)
