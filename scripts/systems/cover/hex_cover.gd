class_name HexCover
extends RefCounted

var change_seconds := 0.45
var step_seconds := 0.07

var _cells: BoardCells
var _size := Vector2i.ZERO
var _amounts: Dictionary[Vector2i, float] = {}
var _targets: Dictionary[Vector2i, float] = {}
var _waits: Dictionary[Vector2i, float] = {}
var _data := PackedByteArray()
var _texture: ImageTexture


func _init(cells: BoardCells) -> void:
	_cells = cells
	_size = Vector2i(cells.texture.get_size())
	_data.resize(_size.x * _size.y)
	_texture = ImageTexture.create_from_image(_image())


func apply(material: ShaderMaterial, grid: HexGrid) -> void:
	_cells.apply(material, grid)
	material.set_shader_parameter(&"cover_tex", _texture)


func set_covered(hexes: Dictionary[Vector2i, bool], steps := Callable()) -> void:
	for hex in hexes:
		_change(hex, 1.0, steps)
	for hex: Vector2i in _amounts.keys():
		if not hexes.has(hex):
			_change(hex, 0.0, steps)


func finish() -> void:
	for hex in _targets:
		_set_amount(hex, _targets[hex])
	_targets.clear()
	_waits.clear()
	_texture.update(_image())


func advance(delta: float) -> void:
	if _targets.is_empty():
		return
	for hex: Vector2i in _targets.keys():
		if _waits[hex] > 0.0:
			_waits[hex] -= delta
			continue
		_set_amount(hex, move_toward(amount(hex), _targets[hex], delta / change_seconds))
		if amount(hex) == _targets[hex]:
			_targets.erase(hex)
			_waits.erase(hex)
	_texture.update(_image())


func amount(hex: Vector2i) -> float:
	return _amounts.get(hex, 0.0)


func _change(hex: Vector2i, to: float, steps: Callable) -> void:
	if _targets.get(hex, amount(hex)) == to:
		return
	_targets[hex] = to
	_waits[hex] = steps.call(hex) * step_seconds if steps.is_valid() else 0.0


func _set_amount(hex: Vector2i, value: float) -> void:
	if value > 0.0:
		_amounts[hex] = value
	else:
		_amounts.erase(hex)
	var at := hex + _cells.offset
	if Rect2i(Vector2i.ZERO, _size).has_point(at):
		_data[at.y * _size.x + at.x] = roundi(value * 255.0)


func _image() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_R8, _data)
