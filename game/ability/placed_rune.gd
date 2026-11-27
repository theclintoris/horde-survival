extends Node3D
class_name PlacedRune

## Consecration's ground: one flat `Aura` pulse per interval on the run's own
## clamped clock. The node owns only the circle and its timer; Main resolves the
## damage through `CombatWiring` and lands the heal, because mitigation and the
## hero's missing health are both the run's business.
##
## `position` is used rather than `global_position` for the same reason `Aura`
## does: tests (and a run torn down outside the scene tree) hand in unparented
## bodies, and then `position` is the only frame they share.

var radius := 0.0
var duration := 0.0
var damage := 0.0
var heal := 0.0
var time_left := 0.0

var _aura := Aura.new()

func setup(new_radius: float, new_duration: float, new_damage: float, new_heal: float) -> void:
	radius = maxf(new_radius, 0.0)
	duration = maxf(new_duration, 0.0)
	damage = maxf(new_damage, 0.0)
	heal = maxf(new_heal, 0.0)
	time_left = duration
	_aura.configure(radius, 1.0)

## Advances the rune by one clamped step and reports what this frame caught:
## every `Enemy` inside the circle on a pulse, and the heal due to the owner
## while the owner stands in it.
func tick(delta: float, enemies: Array, owner: Node3D) -> Dictionary:
	var step := minf(delta, RunClock.MAX_STEP)
	time_left = maxf(0.0, time_left - step)
	var damaged: Array = []
	for body in _aura.tick(step, position, enemies):
		if body is Enemy:
			damaged.append(body)
	var healed := 0.0
	if heal > 0.0 and _contains(owner):
		healed = heal
	return {"damaged": damaged, "healed": healed}

func expired() -> bool:
	return time_left <= 0.0

## Y is ignored: the rune is a flat circle and a body standing on it is inside.
## The torus wrap keeps a rune and a hero on opposite sides of the seam together.
func _contains(owner: Node3D) -> bool:
	if owner == null:
		return false
	return Torus.wrap_point(owner.position - position).length() <= radius
