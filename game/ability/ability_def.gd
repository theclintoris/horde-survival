extends Resource
class_name AbilityDef

@export var id := ""
@export var display_name := ""
@export var base_1 := 18.0
@export var cadence := 1.20
@export var range_m := 14.0
@export var area := 2.5
## Full width of a `line` emitter's corridor, in metres. Its `area` still feeds
## the recipe; Reach grows the corridor's length, not its width.
@export var line_width := 1.2
## Metres a `mobility` emitter carries the caster. Zero for every row that does
## not move the body.
@export var distance := 0.0
## Metres per second a `pull_zone` emitter drags a body toward the middle. Zero
## for every row with no `pull_strength`, which leaves the field inert.
@export var pull := 0.0
## Fraction of its walk a `slow_field` emitter takes from every body inside it;
## Time Warp's row carries 0.4. Zero for every row without a `slow`, which leaves
## the field's visitors at full speed.
@export var slow := 0.0
@export var base_heal := 0.0
@export var duration := 0.0
## Seconds between the cast and where its payload lands, for a delayed strike.
## Zero for every kit row but Meteor.
@export var delay := 0.0
@export var shield := 0.0
@export var reduction := 0.0
@export var cleanse: Array[String] = []
@export var song_stat := ""
@export var song_amount := 0.0
@export var instant := false
@export var emitter := "projectile"
@export var arc_degrees := 110.0
@export var event_kinds: Array[String] = ["hit"]
@export var max_level := 15
@export var aspects: Array[String] = []
