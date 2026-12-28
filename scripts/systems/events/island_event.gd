class_name IslandEvent
extends Node3D
## Something that comes over an island for a wave or two, every few waves: a
## blizzard, a cloud of ash. Each kind is a scene whose root extends this
## script (Island.event). IslandEvents starts and stops it, and sets `events`
## first, so it can reach the game through it.

@export var display_name: String = "Event"
## What it does and what helps against it, for the player.
@export_multiline var description: String = ""
## Said when it is one wave away.
@export var warning: String = ""
## White, for marking the waves it is there for.
@export var icon: Texture2D
@export var color: Color = Color.WHITE

@export_category("When")
## The first wave it is there for. Bosses come every 10th wave, so mind those.
@export_range(1, 50) var first_wave: int = 7
## From one time to the next, in waves.
@export_range(1, 50) var every: int = 5
## Waves in a row it stays.
@export_range(1, 10) var lasts: int = 1

## Set by IslandEvents before it enters the tree.
var events: IslandEvents
var is_on := false


## Whether it is there during wave `number`.
func covers(number: int) -> bool:
	return number >= first_wave and (number - first_wave) % every < lasts


## The next wave from `number` on that it starts with.
func next_start(number: int) -> int:
	return first_wave + ceili(maxi(number - first_wave, 0) / float(every)) * every


## How many waves it still stays, counting `number`, one it covers.
func waves_left(number: int) -> int:
	return lasts - (number - first_wave) % every


## `at_once`: it was there already, as when a saved game is loaded.
func start(at_once := false) -> void:
	is_on = true
	_start(at_once)


func stop() -> void:
	is_on = false
	_stop()


func _start(_at_once: bool) -> void:
	pass


## Undoes everything it did.
func _stop() -> void:
	pass
