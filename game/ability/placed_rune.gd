extends Node3D
class_name PlacedRune

## Consecration's ground: one `Aura` interval on the run's own clamped clock.
## The node owns the circle, its timer and which enemies the circle caught; Main
## resolves the damage through `CombatWiring` and lands the heal itself, because
## mitigation and the hero's missing health are both the run's business.
##
## Containment is the torus test `_reduction` uses, not `Aura`'s flat offset: at
## the world seam a body two metres away reports a world apart.
##
## `position` is used rather than `global_position` for the same reason `Aura`
## does: tests (and a run torn down outside the scene tree) hand in unparented
## bodies, and then `position` is the only frame they share.

var radius := 0.0
var arena_span := Torus.SPAN
var owner_id := 0
var duration := 0.0
var damage := 0.0
## The row's raw heal. Main lands the real amount through `HealMath` on each
## pulse, so a heal card picked mid-rune scales the next one.
var heal := 0.0
## Whether the cast that placed this rune rolled a crit, so its burn prints as
## one on every pulse.
var crit := false
var time_left := 0.0
## Set by Main before the rune starts ticking; the landing recomputes from these
## every pulse rather than freezing the number at cast time.
var definition: AbilityDef = null
## The casting spell's Strength ranks. The pulse heal derives its multiplier from
## them, so a Strength card picked mid-rune raises the next pulse.
var strength_ranks := 0
## The casting spell's Multicast ranks. Each rank repeats the pulse's burn and
## heal; the rune itself stays one circle.
var multicast_ranks := 0

var _aura := Aura.new()

func setup(new_radius: float, new_duration: float, new_damage: float, new_heal: float) -> void:
	radius = maxf(new_radius, 0.0)
	duration = maxf(new_duration, 0.0)
	damage = maxf(new_damage, 0.0)
	heal = maxf(new_heal, 0.0)
	time_left = duration
	_aura.configure(radius, 1.0)

## Advances the rune by one clamped step. `Aura` still owns the rhythm, but its
## target list is empty: containment is decided here with the torus wrap. The
## report says which enemies the pulse caught and whether the owner stood in it
## on that pulse; Main turns both into damage and a heal.
func tick(delta: float, enemies: Array, owner: Node3D) -> Dictionary:
	var step := minf(delta, RunClock.MAX_STEP)
	time_left = maxf(0.0, time_left - step)
	var seen := _aura.pulses()
	_aura.tick(step, position, [])
	var pulsed := _aura.pulses() != seen
	var damaged: Array = []
	if pulsed:
		for body in enemies:
			if body is Enemy and _contains(body):
				damaged.append(body)
	var owner_inside := pulsed and _contains(owner)
	return {"damaged": damaged, "owner_inside": owner_inside}

func expired() -> bool:
	return time_left <= 0.0

## Y is ignored: the rune is a flat circle and a body standing on it is inside.
## The torus wrap keeps a rune and a hero on opposite sides of the seam together.
func _contains(body: Node3D) -> bool:
	if body == null:
		return false
	return Torus.wrap_point(body.position - position, arena_span).length() <= radius
