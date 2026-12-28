class_name IconRow
extends RefCounted
## Puts map icons side by side in one picture, each on a dark disc, so a single
## Sprite3D facing the camera can show them all in a straight row.

const DISC := 72
const GAP := 8
const ICON := 48
const DISC_COLOR := Color(0.09, 0.14, 0.2, 0.85)

static var _made: Dictionary[Array, Texture2D] = {}


static func of(icons: Array[Texture2D]) -> Texture2D:
	var key: Array = icons.map(func(icon: Texture2D) -> String: return icon.resource_path)
	if _made.has(key):
		return _made[key]
	var row := Image.create_empty(icons.size() * (DISC + GAP) - GAP, DISC, false, Image.FORMAT_RGBA8)
	for i in icons.size():
		var corner := Vector2i(i * (DISC + GAP), 0)
		_draw_disc(row, corner)
		var icon := icons[i].get_image()
		if icon.is_compressed():
			icon.decompress()
		icon.clear_mipmaps()
		icon.convert(Image.FORMAT_RGBA8)
		icon.resize(ICON, ICON, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		row.blend_rect(icon, Rect2i(0, 0, ICON, ICON), corner + Vector2i.ONE * ((DISC - ICON) / 2))
	row.generate_mipmaps()
	_made[key] = ImageTexture.create_from_image(row)
	return _made[key]


static func _draw_disc(image: Image, corner: Vector2i) -> void:
	var middle := Vector2.ONE * (DISC - 1) * 0.5
	for y in DISC:
		for x in DISC:
			var color := DISC_COLOR
			color.a *= clampf(DISC * 0.5 - middle.distance_to(Vector2(x, y)), 0.0, 1.0)
			image.set_pixelv(corner + Vector2i(x, y), color)
