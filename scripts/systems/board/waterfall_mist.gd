class_name WaterfallMist
extends MultiMeshInstance3D

const PUFFS_PER_LEVEL := 1.5
const MOST_PUFFS := 14
const TALLEST := 24.0
const LEAST_DROP := 1.5


static func make(noise: Texture2D) -> WaterfallMist:
	var mist := WaterfallMist.new()
	mist.name = "WaterfallMist"
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/board/mist.gdshader")
	look.set_shader_parameter(&"noise_tex", noise)
	mist.material_override = look
	return mist


func lay(grid: HexGrid) -> void:
	var spots: Array[Transform3D] = []
	var customs: Array[Color] = []
	for hex in grid.lakes:
		var top := grid.top_y(hex)
		var here := grid.axial_to_world(hex)
		for k in 6:
			var beside := hex + HexGrid.DIRECTIONS[k]
			var foot := grid.top_y(beside)
			var drop := (top - foot) / grid.height_step
			if drop < LEAST_DROP:
				continue
			var out := (grid.axial_to_world(beside) - here).normalized()
			var along := out.cross(Vector3.UP)
			var middle := here + out * grid.hex_size * (HexGrid.SQRT3 * 0.5 + BoardTerrain.LIP)
			for i in mini(ceili(drop * PUFFS_PER_LEVEL), MOST_PUFFS):
				var size := grid.hex_size * (0.28 + 0.03 * minf(drop, TALLEST))
				var dice := float(posmod(hash([hex, k, i]), 1000)) / 1000.0
				var side := (float(posmod(hash([hex, k, i, 1]), 1000)) / 1000.0 - 0.5) * grid.hex_size
				var at := middle + along * side
				at.y = foot
				spots.append(Transform3D(Basis(along, Vector3.UP, out * size * 0.7), at))
				customs.append(Color(dice, size, 0.0))
	multimesh = null
	if spots.is_empty():
		return
	var puffs := MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = spots.size()
	for i in spots.size():
		puffs.set_instance_transform(i, spots[i])
		puffs.set_instance_custom_data(i, customs[i])
	multimesh = puffs
