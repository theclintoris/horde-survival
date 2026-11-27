extends RefCounted
class_name HealMath

## The same 8%-per-level curve DamageModel uses for damage, applied to the heal
## multiplier instead of the base, so the player sees one heal number.
const LEVEL_GROWTH := 0.08

static func mult(class_affinity: float, level: int, mods: RunModifiers) -> float:
	var level_term := 1.0 + LEVEL_GROWTH * float(maxi(level, 1) - 1)
	var drafted := mods.mult("heal_mult") if mods != null else 1.0
	return class_affinity * level_term * drafted

static func landing(def: AbilityDef, heal_mult: float, missing_hp: float, zone: bool, allies: int) -> float:
	var factor := 1.0
	if not zone:
		factor = 0.5 if allies == 0 else 0.0
	return clampf(def.base_heal * heal_mult * factor, 0.0, maxf(0.0, missing_hp))
