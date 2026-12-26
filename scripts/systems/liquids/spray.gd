class_name Spray
extends RefCounted
## What a sprayer puts on enemies: its liquid with the tower's own numbers.
## The tower keeps one and changes it as it levels up; coatings hold on to it.

var liquid: Liquid
## How fast it covers, as a multiple of the liquid's rate.
var flow := 1.0
## Seconds it takes to wear off.
var wear_seconds := 3.0
## Damage per second it burns with, if it burns.
var burn_dps := 0.0
## Of its tower; 0 if none (see Damage.level_factor()).
var tower_level := 0
## Seconds it stops the covered for, on top of the liquid's own.
var stop_extra := 0.0


## The share of a full cover that `seconds` under it give.
func share_in(seconds: float) -> float:
	return seconds * flow / liquid.fill_seconds
