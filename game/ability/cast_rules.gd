extends RefCounted
class_name CastRules

## Persistent effects live on the ground or on the body, so they fire on their
## cooldown whether or not anything is in range. Everything else needs a reason.
const PERSISTENT: Array[String] = ["aura", "barrier", "placed_rune"]

static func wants(def: AbilityDef, cooldown_ready: bool, context: Dictionary) -> bool:
	if def == null or not cooldown_ready:
		return false
	if def.emitter == "revive":
		var target: Vector3 = context.get("revive_target", Vector3.INF)
		return target.is_finite()
	if def.emitter in ["song", "piper"]:
		var target: Vector3 = context.get("support_target", Vector3.INF)
		return target.is_finite()
	if PERSISTENT.has(def.emitter):
		return true
	if def.base_heal > 0.0:
		var missing := float(context.get("missing_hp", 0.0))
		return missing > 0.0 and missing >= float(context.get("landing_heal", 0.0))
	return bool(context.get("enemy_in_range", false))
