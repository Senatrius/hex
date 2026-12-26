class_name HexCover
extends RefCounted
## Something that lies over whole hexes: snow, smoke. Keeps how much of it lies
## on each, 0 to 1, as a small texture with one texel per hex, laid out like
## BoardCells. cover.gdshaderinc makes one mass of it that rounds off along the
## border of every bare hex.
##
## Which hexes are covered is decided elsewhere, and at once; here it only comes
## and goes smoothly, hex by hex.

## Seconds a hex takes to clear or to be covered.
var change_seconds := 0.45
## Seconds between one step and the next (see set_covered()).
var step_seconds := 0.07

var _cells: BoardCells
var _size := Vector2i.ZERO
var _amounts: Dictionary[Vector2i, float] = {}
## What each changing hex is changing to, and how long until it starts.
var _targets: Dictionary[Vector2i, float] = {}
var _waits: Dictionary[Vector2i, float] = {}
var _data := PackedByteArray()
var _texture: ImageTexture


func _init(cells: BoardCells) -> void:
	_cells = cells
	_size = Vector2i(cells.texture.get_size())
	_data.resize(_size.x * _size.y)
	_texture = ImageTexture.create_from_image(_image())


## Points a cover's material at this and at the board.
func apply(material: ShaderMaterial, grid: HexGrid) -> void:
	_cells.apply(material, grid)
	material.set_shader_parameter(&"cover_tex", _texture)


## From now on it lies on `hexes` and nowhere else. `steps` tells how many steps
## later than the first each changing hex goes (func(hex) -> int), so a change
## can spread out from somewhere.
func set_covered(hexes: Dictionary[Vector2i, bool], steps := Callable()) -> void:
	for hex in hexes:
		_change(hex, 1.0, steps)
	for hex: Vector2i in _amounts.keys():
		if not hexes.has(hex):
			_change(hex, 0.0, steps)


## Skips to the end of all changes.
func finish() -> void:
	for hex in _targets:
		_set_amount(hex, _targets[hex])
	_targets.clear()
	_waits.clear()
	_texture.update(_image())


## Goes on with the changes. Call every frame.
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


## How much lies on `hex` as drawn now, 0 to 1.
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
