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

@export_group("Bosses")
## Comes on top of every boss_every-th generated wave (hand-made waves bring
## their own). None: no bosses.
@export var boss_kind: EnemyKind
@export_range(1, 100) var boss_every: int = 10
## A boss wave adds one more boss every this many boss waves (1, 1, 1, 2...).
@export_range(1, 20) var bosses_grow_every: int = 3
## Walk round the bosses of generated waves, this many for each, paid for out
## of the wave's budget. Not before the kind's first_wave. None: no guards.
@export var guard_kind: EnemyKind
@export_range(0, 20) var guards_per_boss: int = 3
## Share of the wave's budget still spent on the rest of a boss wave.
@export_range(0.0, 1.0, 0.05) var boss_escort: float = 0.6

@export_group("Difficulty")
## Wave 1's threat budget (a grunt costs 1; see EnemyKind.threat).
@export var budget_first: float = 6.0
## Budget added every wave.
@export var budget_per_wave: float = 2.0
## On top of that, the budget grows by this share every wave, compounding.
## Kept at 0 so waves get stronger rather than ever more crowded.
@export_range(0.0, 0.2, 0.005) var budget_growth: float = 0.0
## Its own climb in health and enemy levels, from the numbers here, instead of
## the GameBalance's. For islands that need a very different one.
@export var own_curve: bool = false
## How steeply enemies' health climbs: wave w has 1 + health_growth x
## (w ^ health_power - 1) times the health in their scenes. Wave 1 is always 1.
@export_range(0.0, 1.0, 0.005) var health_growth: float = 0.32
## The bend of that climb. 1 is a straight line; above 1 it rises gently at
## first and ever faster, without the wall that compounding runs into. Close to
## a line on purpose: with a stronger bend (it was 0.07 and 1.7, about the same
## from wave 25 on) waves 6 to 18 were so soft that towers bought and placed
## at random held them.
@export_range(1.0, 2.0, 0.01) var health_power: float = 1.25
## The whole island's health multiplier, from wave 1 on, for harder islands.
@export_range(0.1, 10.0, 0.05) var difficulty: float = 1.0
## For games without an end: from this wave on, health also grows by late_growth
## every wave, compounding, so that no defence holds for ever.
@export_range(1, 200) var late_from: int = 30
@export_range(0.0, 0.5, 0.005) var late_growth: float = 0.0

@export_group("Enemy level")
## Towers below an enemy's level do less damage to it (Damage.level_factor()), so
## a crowd of level 1 towers wears thin in the end. Enemies are one level
## higher every this many waves (0: never), counted from this wave on.
@export_range(0, 20) var level_every: int = 2
@export_range(0, 100) var level_after: int = 10
@export_range(0, 50) var top_enemy_level: int = 20

@export_group("Capitals")
## Every capital taken adds this share to enemies' health, and to the gold they
## pay. For islands with several: 0 on those where it is the end.
@export_range(0.0, 2.0, 0.05) var health_per_capital: float = 0.0
@export_range(0.0, 2.0, 0.05) var pay_per_capital: float = 0.0


## The threat budget of wave `wave`.
func budget(wave: int) -> float:
	return (budget_first + budget_per_wave * (wave - 1)) * pow(1.0 + budget_growth, wave - 1)


## What enemies' health is multiplied by in wave `wave`.
func health_factor(wave: int, balance: GameBalance) -> float:
	var growth := health_growth if own_curve else balance.health_growth
	var power := health_power if own_curve else balance.health_power
	return difficulty * (1.0 + growth * (pow(wave, power) - 1.0)) \
			* pow(1.0 + late_growth, maxi(wave - late_from, 0))


## The level of wave `wave`'s enemies; 1 is as weak as any tower.
func enemy_level(wave: int, balance: GameBalance) -> int:
	var every := level_every if own_curve else balance.level_every
	if every == 0:
		return 1
	var after := level_after if own_curve else balance.level_after
	var top := top_enemy_level if own_curve else balance.top_enemy_level
	@warning_ignore("integer_division")
	return clampi((wave - after) / every, 1, top)


## Bosses in wave `wave` if it's generated (0 if none).
func bosses(wave: int) -> int:
	if boss_kind == null or wave % boss_every != 0:
		return 0
	return 1 + (wave / boss_every - 1) / bosses_grow_every


## Bodyguards in wave `wave` if it's generated (0 if none).
func guards(wave: int) -> int:
	return 0 if guard_kind == null or wave < guard_kind.first_wave else bosses(wave) * guards_per_boss


## The hand-made wave `wave`, or null.
func set_piece(wave: int) -> WaveSetPiece:
	for piece in set_pieces:
		if piece.wave == wave:
			return piece
	return null
