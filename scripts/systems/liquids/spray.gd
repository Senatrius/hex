class_name Spray
extends RefCounted

var liquid: Liquid
var flow := 1.0
var wear_seconds := 3.0
var burn_dps := 0.0
var source: TowerTally
var stop_extra := 0.0


func share_in(seconds: float) -> float:
	return seconds * flow / liquid.fill_seconds
