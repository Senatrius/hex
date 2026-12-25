class_name Puddles
extends RefCounted
## Draws liquid on the ground: a flat, see-through patch per hex.


## Patches on those of `hexes` that are land, `size` of a hex wide. In global
## space: put the node at the origin.
static func build(grid: HexGrid, map_transform: Transform3D, hexes: Array[Vector2i],
		color: Color, size: float) -> MultiMeshInstance3D:
	var patch := CylinderMesh.new()
	patch.top_radius = size * grid.hex_size
	patch.bottom_radius = size * grid.hex_size
	patch.height = 0.02 * grid.hex_size
	patch.radial_segments = 6
	patch.rings = 1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.15
	patch.material = material
	var cells: Array[Vector2i] = []
	for hex in hexes:
		if grid.has_hex(hex) and grid.get_height(hex) > 0:
			cells.append(hex)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = patch
	multimesh.instance_count = cells.size()
	for i in cells.size():
		var spot := grid.axial_to_world(cells[i])
		spot.y = grid.road_y(Vector2(spot.x, spot.z), grid.get_height(cells[i]))
		# Just above the road, so it shows there too.
		spot = map_transform * spot + map_transform.basis.y.normalized() * 0.05 * grid.hex_size
		# A little turned per cell, so the patches don't look stamped.
		var turn := Basis(Vector3.UP, 0.15 * sin(cells[i].x * 1.7 + cells[i].y * 2.3))
		multimesh.set_instance_transform(i, Transform3D(map_transform.basis * turn, spot))
	var puddles := MultiMeshInstance3D.new()
	puddles.name = "Puddles"
	puddles.top_level = true
	puddles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puddles.multimesh = multimesh
	return puddles
