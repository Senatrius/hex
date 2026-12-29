class_name FirstDraw
extends Node3D
## Draws things once, behind something that covers the screen, so that the pause
## for getting them ready (compiling their shaders, sending their meshes to the
## graphics card) comes while the game loads and not when the player first uses
## them. Free it after FRAMES frames.

## Drawn frames it takes for everything to have been used.
const FRAMES := 3
## They stand in rows of this many, each this big, with the camera one away.
## They have to show: some drivers only get ready what reaches a pixel.
const COLUMNS := 16
const SIZE := 0.03

var _count := 0


func _ready() -> void:
	# They need to be in the tree to start.
	for particles in find_children("*", "CPUParticles3D", true, false) \
			+ find_children("*", "GPUParticles3D", true, false):
		particles.set(&"emitting", true)


## Draws `meshes`, scattered ones and single ones, and `models` in front of
## `camera`. Models are freed with it.
static func of(camera: Camera3D, meshes: Array[Mesh], models: Array[Node3D]) -> FirstDraw:
	var all := FirstDraw.new()
	# Between near and far, wherever the camera is zoomed to.
	var away := maxf(camera.near * 4.0, 1.0)
	all.position = Vector3.FORWARD * away
	all.scale = Vector3.ONE * away
	for mesh in meshes:
		for has_colors: bool in [true, false]:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_colors = has_colors
			multimesh.mesh = mesh
			multimesh.instance_count = 1
			multimesh.set_instance_transform(0, Transform3D.IDENTITY)
			if has_colors:
				multimesh.set_instance_color(0, Color.WHITE)
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = multimesh
			all._stand(instance, mesh.get_aabb().get_longest_axis_size())
	for model in models:
		all._stand(model, 1.0)
	camera.add_child(all)
	return all


## One of each of `scenes` for of(), and of every scene they name in turn (a
## tower's shot, what that leaves where it lands, a cart's cargo...). Only their
## looks: no scripts, and everything in them showing.
static func looks_of(scenes: Array[PackedScene]) -> Array[Node3D]:
	var looks: Array[Node3D] = []
	var seen: Dictionary[PackedScene, bool] = {}
	var left := scenes.duplicate()
	while not left.is_empty():
		var scene: PackedScene = left.pop_back()
		if scene == null or seen.has(scene):
			continue
		seen[scene] = true
		var root := scene.instantiate()
		var nodes := root.find_children("*", "", true, false)
		nodes.append(root)
		for node in nodes:
			if node.get_script() == null:
				continue
			for property in node.get_property_list():
				# Exported ones only: others may want the tree.
				if property["type"] == TYPE_OBJECT and property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE \
						and property["usage"] & PROPERTY_USAGE_EDITOR:
					var named := node.get(property["name"]) as PackedScene
					if named != null:
						left.append(named)
		if not root is Node3D:
			root.free()
			continue
		for node in nodes:
			node.set_script(null)
			if node is Node3D:
				(node as Node3D).visible = true
		looks.append(root)
	return looks


func _stand(model: Node3D, size: float) -> void:
	@warning_ignore("integer_division")
	var at := Vector2i(_count % COLUMNS, _count / COLUMNS)
	_count += 1
	model.scale = Vector3.ONE * SIZE / maxf(size, 0.001)
	model.position = Vector3(at.x - COLUMNS * 0.5, 4.0 - at.y, 0.0) * SIZE * 1.2
	add_child(model)
