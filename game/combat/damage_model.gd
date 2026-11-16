extends RefCounted
class_name DamageModel

const CRIT_CAP := 0.50

static func char_dps(class_damage: float) -> float:
	return 5.0 * class_damage / 100.0

static func ability_base(base_1: float, level: int, kill_stacks: int = 0, stack_rate: float = 0.0) -> float:
	return base_1 * (1.0 + 0.08 * float(level - 1) + stack_rate * float(kill_stacks))

static func hit(char_dps_value: float, cadence: float, base: float, g: float, s: float) -> float:
	return (char_dps_value * cadence + base) * (1.0 + g) * (1.0 + s)

static func crit_multiplier(crit_chance: float, crit_damage: float) -> float:
	var chance: float = clampf(crit_chance, 0.0, CRIT_CAP)
	return 1.0 + chance * (1.0 + crit_damage)

static func expected_hit(char_dps_value: float, cadence: float, base: float, g: float, s: float, crit_chance: float, crit_damage: float) -> float:
	return hit(char_dps_value, cadence, base, g, s) * crit_multiplier(crit_chance, crit_damage)
