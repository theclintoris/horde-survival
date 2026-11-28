extends Node
class_name Ability

signal cast_fired(origin: Vector3, target: Vector3, damage: float)

var definition: AbilityDef
## The displayed level (`1 + the build's ranks`). The HUD, co-op rows and the
## imbue gate still read it; no spell number is derived from it.
var level := 1
## Aspect ranks for this spell, copied from the build by `Main`. A rank the
## build has never written is zero, so a hand-built def measures as its row.
var ranks: Dictionary = {}
## Index this instance occupies in the build's slot order, kept in step by `Main`.
var slot := 0
var origin := Vector3.ZERO
var casts := 0
var last_target := Vector3.ZERO
var last_damage := 0.0
## Whether the cast behind `last_damage` rolled a crit, so the damage view can
## read the same roll the number did.
var last_crit := false
var cast_speed_multiplier := 1.0
var bonus_area := 1.0
var _bonus_cast_speed := 0.0
var character_dps := 0.0
var damage_bonus := 0.0
var crit_chance := 0.0
var crit_damage := 0.0
var _cooldown := 0.0
## The value `_cooldown` was last armed with, so the HUD can draw the wait as a
## fraction of the spell's own re-arm time (a weapon's cadence, an aura's
## duration) instead of guessing at a single global scale.
var _rearm := 0.0
var _rng := RandomNumberGenerator.new()

func tick(delta: float, enemies: Array, context: Dictionary = {}) -> void:
	_cooldown = maxf(0.0, _cooldown - minf(delta, 0.10))
	if _cooldown > 0.0:
		return
	var target := _nearest(enemies)
	var probe := {
		"enemy_in_range": target != null,
		"missing_hp": float(context.get("missing_hp", 0.0)),
		"landing_heal": float(context.get("landing_heal", 0.0)),
	}
	if not CastRules.wants(definition, true, probe):
		return
	var step := cast_cadence()
	_cooldown = maxf(step, effect_duration()) if definition.cadence <= 0.0 else step
	_rearm = _cooldown
	casts += 1
	if target == null:
		# A persistent effect or a heal: it happens where the caster stands. The
		# cast still carries its damage: a rune placed with nothing in sight
		# burns for its aspect-scaled base with the same draft bonus and crit
		# roll a target in range would get. A heal-only row has no base and
		# carries 0.
		last_target = origin
		last_damage = _cast_damage(step)
		cast_fired.emit(origin, origin, last_damage)
		return
	last_target = _position_of(target)
	last_damage = _cast_damage(step)
	var aim := last_target
	if target is Enemy:
		var travel_time := minf(origin.distance_to(last_target) / Projectile.SPEED, 0.45)
		aim += target.velocity * travel_time
	cast_fired.emit(origin, aim, last_damage)

## The number a cast carries: its aspect-scaled base, the draft's damage bonus
## and the crit roll, rolled once per cast. The character DPS term belongs to
## weapons. A nova, aura or rune resolves exactly its own `base`, and a heal row
## has none, so a heal cast with an enemy nearby must never double as a burst.
func _cast_damage(step: float) -> float:
	var raw := base()
	var dps := character_dps if definition.emitter == "weapon" else 0.0
	var damage := DamageModel.hit(dps, step, raw, damage_bonus, 0.0)
	last_crit = false
	if _rng.randf() < clampf(crit_chance, 0.0, DamageModel.CRIT_CAP):
		damage *= 2.0 + crit_damage
		last_crit = true
	return damage

## How ready the spell is: 1.0 the moment it can cast, falling to 0.0 right
## after a cast and climbing back as the cooldown burns. A spell that never
## armed reads ready.
func cooldown_fraction() -> float:
	if _rearm <= 0.0:
		return 1.0
	return clampf(1.0 - _cooldown / _rearm, 0.0, 1.0)

func apply_modifiers(mods: RunModifiers) -> void:
	bonus_area = mods.mult("area_mult")
	_bonus_cast_speed = mods.mult("cast_speed_mult") - 1.0

## One aspect's invested ranks. A rank the build has never written is zero.
func rank(aspect: String) -> int:
	return int(ranks.get(aspect, 0))

## The row's fields grown by their signature aspect. Everything a spell does is
## one of these five curves; `Strength` also feeds heals, and `Speed` is
## multiplicative rather than additive.
func _growth(aspect: String) -> float:
	return 1.0 + Aspects.per_rank(aspect) * float(rank(aspect))

## The cast's damage base: the row's base grown by Strength.
func base() -> float:
	return definition.base_1 * _growth(Aspects.STRENGTH)

## The heal's base: the row's heal grown by the same Strength curve. The live
## landing still runs through `HealMath`, whose multiplier carries the same
## ranks, so this is the number a card face or a future seam can name.
func heal_base() -> float:
	return definition.base_heal * _growth(Aspects.STRENGTH)

## Seconds between casts. Speed is multiplicative -- every rank removes the same
## fraction of what is left -- and the floor keeps a deep stack from asking for
## a zero-second cadence. The step lives in `Aspects.PER_RANK`, never here.
func cast_cadence() -> float:
	var speed := pow(1.0 - Aspects.per_rank(Aspects.SPEED), float(rank(Aspects.SPEED)))
	return maxf(0.05, cadence(definition.cadence) * speed)

## How far the spell looks for a target: the row's reach grown by Reach.
func cast_range() -> float:
	return definition.range_m * _growth(Aspects.REACH)

## The ground the cast covers, after Reach and the draft's area scroll.
func cast_area() -> float:
	return definition.area * _growth(Aspects.REACH) * bonus_area

## One firing plus one per Multicast rank.
func multicast_targets() -> int:
	return 1 + rank(Aspects.MULTICAST)

## A barrier's shield, grown by Shield.
func shield_value() -> float:
	return definition.shield * _growth(Aspects.SHIELD)

## A persistent effect's lifetime, grown by Duration.
func effect_duration() -> float:
	return definition.duration * _growth(Aspects.DURATION)

## A ground effect's guard, two points a rank and never past half.
func reduction_value() -> float:
	return minf(definition.reduction + Aspects.per_rank(Aspects.REDUCTION) * float(rank(Aspects.REDUCTION)), 0.50)

func area() -> float:
	return cast_area()

func emitter_kind() -> String:
	return definition.emitter if definition != null else ""

func cadence(base: float) -> float:
	return base / (cast_speed_multiplier * (1.0 + _bonus_cast_speed))

func bonus_cast_speed() -> float:
	return _bonus_cast_speed

func _position_of(node: Node3D) -> Vector3:
	return node.global_position if node.is_inside_tree() else node.position

func _nearest(enemies: Array) -> Node3D:
	var best: Node3D = null
	var reach := cast_range()
	var best_distance := reach * reach
	for enemy in enemies:
		if not (enemy is Node3D) or enemy.is_queued_for_deletion():
			continue
		var distance: float = _position_of(enemy).distance_squared_to(origin)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best
