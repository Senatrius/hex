class_name LightningMesh
extends RefCounted
## Draws lightning: jagged ribbons facing the camera. In global space, so give
## the mesh to a node at the origin.


## A node for such a mesh: unlit, see-through, and staying at the origin.
static func make_node(color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.top_level = true
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	node.material_override = material
	return node


## Ribbons `width` wide through each of `paths` (arrays of points), kinked
## `kinks` times between two points by up to `jag` of their distance. `rng`
## decides the shape: the same seed draws the same bolt.
static func build(paths: Array, width: float, camera: Camera3D, rng: RandomNumberGenerator,
		kinks: int = 2, jag: float = 0.06) -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array[Vector3] in paths:
		for i in range(1, path.size()):
			_add_stretch(mesh, path[i - 1], path[i], width, camera, rng, kinks, jag)
	mesh.surface_end()
	return mesh


static func _add_stretch(mesh: ImmediateMesh, a: Vector3, b: Vector3, width: float,
		camera: Camera3D, rng: RandomNumberGenerator, kinks: int, jag: float) -> void:
	var away := a.distance_to(b) * jag
	var before := a
	for k in range(1, kinks + 2):
		var here := b
		if k <= kinks:
			here = a.lerp(b, k / (kinks + 1.0)) + Vector3(rng.randf_range(-away, away),
					rng.randf_range(-away, away), rng.randf_range(-away, away))
		var to_camera := (camera.global_position - before) if camera != null else Vector3.UP
		var side := (here - before).cross(to_camera).normalized() * width * 0.5
		for vertex: Vector3 in [before - side, before + side, here + side,
				before - side, here + side, here - side]:
			mesh.surface_add_vertex(vertex)
		before = here
