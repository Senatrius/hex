extends RefCounted
class_name OutlineChunks
## Cuts level outlines into square chunks, so every chunk can be meshed on its
## own. Outlines are cut exactly where they cross a chunk border, and both
## chunks get the same cut point, so neighbouring chunks meet without seams.
##
## Usage: add every loop of every level with add_loop(), then ask each chunk for
## its wall pieces (pieces()) and its top face outlines (top_loops()).


## A stretch of outline inside one chunk, with the per-point data the mesh needs.
class Piece:
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	var widths := PackedFloat32Array()
	## A whole loop that never leaves its chunk. Open pieces start and end on
	## the chunk border.
	var closed := false

	func add(point: Vector2, normal: Vector2, width: float) -> void:
		points.append(point)
		normals.append(normal)
		widths.append(width)

	func append_piece(other: Piece, skip_first: bool) -> void:
		var start := 1 if skip_first else 0
		points.append_array(other.points.slice(start))
		normals.append_array(other.normals.slice(start))
		widths.append_array(other.widths.slice(start))


## World XZ position of the corner of chunk (0, 0).
var origin: Vector2
var chunk_size: float
## Number of chunks along X and Z.
var count: Vector2i
var level_count: int

## chunk (Vector2i) -> Array indexed by level -> Array[Piece]
var _pieces: Dictionary = {}
## Where outlines cross the horizontal chunk border lines, per level:
## _row_crossings[level][row] holds the X positions of crossings of z = row line.
## Used to tell whether a chunk that no outline passes through is land or not.
var _row_crossings: Array = []


func _init(p_origin: Vector2, p_chunk_size: float, p_count: Vector2i, p_level_count: int) -> void:
	origin = p_origin
	chunk_size = p_chunk_size
	count = p_count
	level_count = p_level_count
	_row_crossings.resize(level_count + 1)
	for level in level_count + 1:
		var rows: Array[PackedFloat32Array] = []
		rows.resize(count.y + 1)
		_row_crossings[level] = rows


## Every chunk in the grid, including those no outline passes through.
func chunks() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for z in count.y:
		for x in count.x:
			result.append(Vector2i(x, z))
	return result


func chunk_rect(chunk: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(chunk) * chunk_size, Vector2.ONE * chunk_size)


func pieces(chunk: Vector2i, level: int) -> Array:
	if not _pieces.has(chunk):
		return []
	return _pieces[chunk][level]


## Splits a closed loop (with one normal and width per point) at every chunk
## border it crosses, and files the pieces under their chunks.
func add_loop(level: int, points: PackedVector2Array, normals: PackedVector2Array,
		widths: PackedFloat32Array) -> void:
	var point_count := points.size()
	var loop_pieces: Array[Piece] = []
	var piece_chunks: Array[Vector2i] = []
	var chunk := _chunk_of(points[0])
	var piece := Piece.new()
	piece.add(points[0], normals[0], widths[0])

	for i in point_count:
		var j := (i + 1) % point_count
		for crossing: Vector3 in _crossings(level, points[i], points[j]):
			var t := crossing.x
			var point := points[i].lerp(points[j], t)
			var normal := normals[i].lerp(normals[j], t).normalized()
			var width := lerpf(widths[i], widths[j], t)
			piece.add(point, normal, width)
			loop_pieces.append(piece)
			piece_chunks.append(chunk)
			# Step into the neighbouring chunk on the other side of this border.
			chunk += Vector2i(int(crossing.y), int(crossing.z))
			piece = Piece.new()
			piece.add(point, normal, width)
		if j != 0:
			piece.add(points[j], normals[j], widths[j])

	if loop_pieces.is_empty():
		piece.closed = true
		_store(chunk, level, piece)
		return

	# The last piece runs back to point 0, where the first piece started. They
	# are in the same chunk, so join them into one.
	piece.add(points[0], normals[0], widths[0])
	piece.append_piece(loop_pieces[0], true)
	loop_pieces[0] = piece
	for k in loop_pieces.size():
		_store(piece_chunks[k], level, loop_pieces[k])


## The closed loops that fill this chunk's part of a level, for its top face:
## open pieces joined up along the chunk border, plus loops that lie entirely
## inside the chunk, plus the whole chunk square if it is land throughout.
func top_loops(chunk: Vector2i, level: int) -> Array[PackedVector2Array]:
	var rect := chunk_rect(chunk)
	var loops: Array[PackedVector2Array] = []
	var open: Array[Piece] = []
	for piece: Piece in pieces(chunk, level):
		if piece.closed:
			loops.append(piece.points)
		else:
			open.append(piece)

	if open.is_empty():
		if _is_land_at_corner(chunk, level):
			loops.append(PackedVector2Array([rect.position,
					rect.position + Vector2(rect.size.x, 0.0), rect.end,
					rect.position + Vector2(0.0, rect.size.y)]))
		return loops

	# Weiler-Atherton against the chunk square. Land is on the left of every
	# piece, so after a piece leaves the chunk, the land continues along the
	# border counter-clockwise until the next piece comes back in.
	var entries := PackedFloat32Array()
	for piece in open:
		entries.append(_border_position(rect, piece.points[0]))
	var used := PackedByteArray()
	used.resize(open.size())

	for start in open.size():
		if used[start] == 1:
			continue
		var polygon := PackedVector2Array()
		var current := start
		while true:
			used[current] = 1
			polygon.append_array(open[current].points)
			var exit_position := _border_position(rect, open[current].points[-1])
			var next := _next_entry(entries, exit_position)
			polygon.append_array(_corners_between(rect, exit_position, entries[next]))
			if next == start:
				break
			if used[next] == 1:
				push_warning("OutlineChunks: outline pieces of chunk %s do not join up" % chunk)
				break
			current = next
		loops.append(polygon)
	return loops


func _store(chunk: Vector2i, level: int, piece: Piece) -> void:
	if not _pieces.has(chunk):
		var levels: Array = []
		for i in level_count + 1:
			levels.append([])
		_pieces[chunk] = levels
	_pieces[chunk][level].append(piece)


func _chunk_of(point: Vector2) -> Vector2i:
	return Vector2i(floori((point.x - origin.x) / chunk_size),
			floori((point.y - origin.y) / chunk_size))


## Where the segment a -> b crosses chunk borders, sorted from a to b, as
## Vector3(t along the segment, chunk step in X, chunk step in Z). Also records
## crossings of horizontal border lines for _is_land_at_corner().
func _crossings(level: int, a: Vector2, b: Vector2) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var from := _chunk_of(a)
	var to := _chunk_of(b)
	if from == to:
		return result

	var step_x := signi(to.x - from.x)
	for line in range(mini(from.x, to.x) + 1, maxi(from.x, to.x) + 1):
		var t := (origin.x + line * chunk_size - a.x) / (b.x - a.x)
		result.append(Vector3(t, step_x, 0))

	var step_z := signi(to.y - from.y)
	for line in range(mini(from.y, to.y) + 1, maxi(from.y, to.y) + 1):
		var t := (origin.y + line * chunk_size - a.y) / (b.y - a.y)
		result.append(Vector3(t, 0, step_z))
		if line >= 0 and line <= count.y:
			_row_crossings[level][line].append(lerpf(a.x, b.x, t))

	if result.size() > 1:
		result.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
	return result


## Even-odd rule along the chunk's lower border line: a point is inside a
## level's land if an odd number of outline crossings lie to its left.
func _is_land_at_corner(chunk: Vector2i, level: int) -> bool:
	if chunk.y < 0 or chunk.y > count.y:
		return false
	var corner_x := origin.x + chunk.x * chunk_size
	var crossings_left := 0
	for x in _row_crossings[level][chunk.y]:
		if x < corner_x:
			crossings_left += 1
	return crossings_left % 2 == 1


## Distance along the chunk border, counter-clockwise from the corner at
## rect.position: bottom edge, right edge, top edge, left edge.
func _border_position(rect: Rect2, point: Vector2) -> float:
	var size := rect.size.x
	var distances := PackedFloat32Array([
		absf(point.y - rect.position.y),
		absf(point.x - rect.end.x),
		absf(point.y - rect.end.y),
		absf(point.x - rect.position.x),
	])
	var edge := 0
	for i in 4:
		if distances[i] < distances[edge]:
			edge = i
	match edge:
		0: return clampf(point.x - rect.position.x, 0.0, size)
		1: return size + clampf(point.y - rect.position.y, 0.0, size)
		2: return 2.0 * size + clampf(rect.end.x - point.x, 0.0, size)
		_: return 3.0 * size + clampf(rect.end.y - point.y, 0.0, size)


## The open piece whose start comes next going counter-clockwise from `position`.
func _next_entry(entries: PackedFloat32Array, position: float) -> int:
	var perimeter := chunk_size * 4.0
	var best := 0
	var best_distance := INF
	for i in entries.size():
		var distance := fposmod(entries[i] - position, perimeter)
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


## The chunk corners passed when walking counter-clockwise along the border
## from one border position to another.
func _corners_between(rect: Rect2, from: float, to: float) -> PackedVector2Array:
	var perimeter := chunk_size * 4.0
	var span := fposmod(to - from, perimeter)
	var corners := [rect.position, rect.position + Vector2(rect.size.x, 0.0), rect.end,
			rect.position + Vector2(0.0, rect.size.y)]
	var passed: Array = []
	for i in 4:
		var distance := fposmod(i * chunk_size - from, perimeter)
		if distance > 0.0 and distance < span:
			passed.append([distance, corners[i]])
	passed.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var result := PackedVector2Array()
	for corner in passed:
		result.append(corner[1])
	return result
