extends Resource
class_name AbilityDef

@export var id := ""
@export var display_name := ""
@export var base_1 := 18.0
@export var cadence := 1.20
@export var range_m := 14.0
@export var area := 2.5
@export var emitter := "projectile"
@export var arc_degrees := 110.0
@export var event_kinds: Array[String] = ["hit"]
@export var max_level := 15
