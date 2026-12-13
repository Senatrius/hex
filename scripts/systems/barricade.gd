class_name Barricade
extends Node3D
## A boulder wedged on a road cell (see the Rockslide combo). No enemy can step
## into its cell (see Enemy.blocked_cells): each one that reaches it waits and
## hacks at it, `siege_dps` each (times its siege_damage), until it breaks. Enemies already in the cell
## when it lands walk on out. Its look lives in barricade.tscn: a unit-radius
## rock, scaled to `radius_cells` and shrinking a little as it is worn down.

## Emitted when it breaks, just before it is freed.
signal broken

@export var max_health: float = 40.0
## Damage each waiting enemy does to it per second.
@export var siege_dps: float = 4.0
@export var radius_cells: float = 0.35
## The rock to scale: built one unit across its radius; the scale it has in the
## scene multiplies on top, to fine-tune a model's size.
@export var rock: Node3D

## Set by whoever drops it, before it enters the tree.
var cell := HexGrid.NO_HEX
var cell_length := 1.0

## On a bridge deck: it blocks enemies on the deck, not the road under it
## (see Enemy.blocked_cells).
var deck := false
var health := 0.0


func _enter_tree() -> void:
	Enemy.blocked_cells[cell] = self


func _exit_tree() -> void:
	if Enemy.blocked_cells.get(cell) == self:
		Enemy.blocked_cells.erase(cell)


var _rock_scale := Vector3.ONE


func _ready() -> void:
	health = max_health
	if rock != null:
		_rock_scale = rock.scale
	_scale_rock()


func _process(delta: float) -> void:
	var waiting := waiting_enemies()
	if waiting.is_empty():
		return
	# Sappers hack harder than the rest (see Enemy.siege_damage).
	var hacking := 0.0
	for enemy in waiting:
		hacking += enemy.siege_damage
	health -= siege_dps * hacking * delta
	_scale_rock()
	if health <= 0.0:
		# Open the cell at once, not at the end of the frame.
		_exit_tree()
		broken.emit()
		queue_free()


## The enemies waiting to step into its cell.
func waiting_enemies() -> Array[Enemy]:
	var waiting: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and enemy.waiting_at == cell:
			waiting.append(enemy)
	return waiting


func _scale_rock() -> void:
	if rock != null:
		var worn := 0.6 + 0.4 * clampf(health / max_health, 0.0, 1.0)
		rock.scale = _rock_scale * radius_cells * cell_length * worn
