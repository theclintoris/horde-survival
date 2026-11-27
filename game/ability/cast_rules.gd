extends RefCounted
class_name CastRules

const PERSISTENT: Array[String] = ["aura", "barrier", "placed_rune"]

static func wants(def: AbilityDef, cooldown_ready: bool, context: Dictionary) -> bool:
	if not cooldown_ready:
		return false
	if def.emitter in PERSISTENT:
		return true
	if def.base_heal > 0.0:
		var missing: float = context.get("missing_hp", 0.0)
		var landing: float = context.get("landing_heal", 0.0)
		return missing > 0.0 and missing >= landing
	return bool(context.get("enemy_in_range", false))
