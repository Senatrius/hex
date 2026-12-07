class_name WaveProfile
extends Resource
## How an island's waves are made (see WavePlan): which enemy kinds come, how
## big and tough waves get, and any waves made by hand. One .tres per island
## (resources/waves/). The same profile and seed always give the same waves,
## so they're fair, learnable, and can be shown ahead.

## The kinds that can come (see EnemyKind for how each comes and goes). The
## first is the fallback when nothing else comes.
@export var kinds: Array[EnemyKind] = []
## Hand-made waves, used instead of generated ones.
@export var set_pieces: Array[WaveSetPiece] = []
@export var wave_seed: int = 1
## At most this many kinds in one generated wave.
@export_range(1, 6) var max_kinds: int = 2

@export_group("Difficulty")
## Wave 1's threat budget (a grunt costs 1; see EnemyKind.threat).
@export var budget_first: float = 6.0
## Budget added every wave.
@export var budget_per_wave: float = 2.0
## On top of that, the budget grows by this share every wave, compounding.
@export_range(0.0, 0.2, 0.005) var budget_growth: float = 0.01
## Enemies' health grows by this share every wave, compounding (wave 1 at
## their scene's health).
@export_range(0.0, 0.2, 0.005) var health_growth: float = 0.05


## The threat budget of wave `wave`.
func budget(wave: int) -> float:
	return (budget_first + budget_per_wave * (wave - 1)) * pow(1.0 + budget_growth, wave - 1)


## What enemies' health is multiplied by in wave `wave`.
func health_factor(wave: int) -> float:
	return pow(1.0 + health_growth, wave - 1)


## The hand-made wave `wave`, or null.
func set_piece(wave: int) -> WaveSetPiece:
	for piece in set_pieces:
		if piece.wave == wave:
			return piece
	return null
