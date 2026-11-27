extends RefCounted
class_name HealMath

## The same 8%-per-level curve DamageModel uses for damage, applied to the heal
## multiplier instead of the base, so the player sees one heal number.
const LEVEL_GROWTH := 0.08

static func mult(class_affinity: float, level: int, mods: RunModifiers) -> float:
	var level_term := 1.0 + LEVEL_GROWTH * float(maxi(level, 1) - 1)
	var drafted := mods.mult("heal_mult") if mods != null else 1.0
	return class_affinity * level_term * drafted

## What a cast would land if the hero were hurt enough: the row's base through
## the class/level/scroll curve, at the solo, party or zone rate. This is the
## number the heal trigger compares the gap against, so it must not be capped by
## the gap -- capping here would make "missing >= landing" true at any gap and
## spend a long cooldown on a one-point heal.
static func potential(def: AbilityDef, heal_mult: float, zone: bool, allies: int) -> float:
	var factor := 1.0
	if not zone:
		factor = 0.5 if allies == 0 else 0.0
	return maxf(def.base_heal * heal_mult * factor, 0.0)

## What a cast actually restores right now: the potential, limited by the health
## that is missing. `potential` is the trigger's number; this is the landing's.
static func landing(def: AbilityDef, heal_mult: float, missing_hp: float, zone: bool, allies: int) -> float:
	return minf(potential(def, heal_mult, zone, allies), maxf(0.0, missing_hp))
