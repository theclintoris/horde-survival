extends Node
class_name Ability

signal cast_fired(origin: Vector3, target: Vector3, damage: float)

var definition: AbilityDef
var level := 1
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
	var step := cadence(definition.cadence)
	_cooldown = maxf(step, definition.duration) if definition.cadence <= 0.0 else step
	_rearm = _cooldown
	casts += 1
	if target == null:
		# A persistent effect or a heal: it happens where the caster stands. The
		# cast still carries its damage: a rune placed with nothing in sight
		# burns for its levelled base with the same draft bonus and crit roll a
		# target in range would get. A heal-only row has no base and carries 0.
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

## The number a cast carries: its levelled base, the draft's damage bonus and the
## crit roll, rolled once per cast. The character DPS term belongs to weapons. A
## nova, aura or rune resolves exactly its own `base`, and a heal row has none, so
## a heal cast with an enemy nearby must never double as a burst.
func _cast_damage(step: float) -> float:
	var base := DamageModel.ability_base(definition.base_1, level)
	var dps := character_dps if definition.emitter == "weapon" else 0.0
	var damage := DamageModel.hit(dps, step, base, damage_bonus, 0.0)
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

func area() -> float:
	return definition.area * bonus_area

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
	var best_distance := definition.range_m * definition.range_m
	for enemy in enemies:
		if not (enemy is Node3D) or enemy.is_queued_for_deletion():
			continue
		var distance: float = _position_of(enemy).distance_squared_to(origin)
		if distance <= best_distance:
			best_distance = distance
			best = enemy
	return best
