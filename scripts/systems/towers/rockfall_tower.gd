class_name RockfallTower
extends Tower
## Rockfall: built only at a cliff's top edge. It drops boulders (a lobbed
## projectile with splash) on the cells at the foot of its cliffs, the ones
## lower than it across a cliff. Cliffs, and the ladders up them, become
## killing grounds (it pairs with Ladder ambush).


## The cells at the foot of the cliffs next to `hex`: neighbours lower than it
## across a cliff (see HexGrid.is_cliff()).
func _init() -> void:
	# Its kind of damage, unless its scene says otherwise.
	damage_type = Damage.Type.CRUSH
	# On the ground: fliers pass over it.
	hits_fliers = false


func covered_cells_at(hex: Vector2i, _p_facing: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if grid == null or not grid.has_hex(hex):
		return cells
	var level := grid.get_height(hex)
	for direction in 6:
		var below := grid.neighbour(hex, direction)
		if grid.has_hex(below) and grid.get_height(below) < level and grid.is_cliff(hex, below):
			cells.append(below)
			# A longer throw reaches further out from the cliff foot.
			var further := below
			for i in extra_reach:
				further = grid.neighbour(further, direction)
				if grid.has_hex(further) and not cells.has(further):
					cells.append(further)
	return cells


## Only where there is a cliff to drop boulders off.
func can_stand_at(hex: Vector2i, p_facing: int) -> bool:
	return not covered_cells_at(hex, p_facing).is_empty()


func placement_hint() -> String:
	return "a free hex at the top of a cliff"
