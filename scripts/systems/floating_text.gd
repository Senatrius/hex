class_name FloatingText
extends Label3D

const SCALE: ZoomScale = preload("res://resources/zoom_scales/label.tres")


static func make(words: String, color: Color, size: float) -> FloatingText:
	var label := FloatingText.new()
	label.text = words
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.008 * size
	return label


static func tag(words: String, color: Color) -> FloatingText:
	var label := make(words, color, 0.15)
	label.fixed_size = true
	label.font_size = 28
	label.outline_size = 8
	return label


static func pop(parent: Node, words: String, at: Vector3, color: Color, hex_size: float,
		seconds: float = 1.0) -> void:
	var label := make(words, color, hex_size * SCALE.factor())
	parent.add_child(label)
	label.global_position = at
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "global_position", at + Vector3.UP * 0.5 * hex_size, seconds)
	tween.tween_property(label, "modulate:a", 0.0, seconds * 0.4).set_delay(seconds * 0.6)
	tween.tween_property(label, "outline_modulate:a", 0.0, seconds * 0.4).set_delay(seconds * 0.6)
	tween.chain().tween_callback(label.queue_free)
