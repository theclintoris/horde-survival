extends RefCounted
class_name DamageModel

const CRIT_CAP := 0.50
const ARMOUR_SCALE := 100.0

static func armour_multiplier(armour: float) -> float:
	return ARMOUR_SCALE / (ARMOUR_SCALE + maxf(armour, 0.0))


static func char_dps(class_damage: float) -> float:
	return 5.0 * class_damage / 100.0

static func ability_base(base_1: float, level: int, kill_stacks: int = 0, stack_rate: float = 0.0) -> float:
	return base_1 * (1.0 + 0.08 * float(level - 1) + stack_rate * float(kill_stacks))

static func hit(char_dps_value: float, cadence: float, base: float, g: float, s: float, mods: RunModifiers = null) -> float:
	var total := (char_dps_value * cadence + base) * (1.0 + g) * (1.0 + s)
	if mods != null:
		total *= mods.mult("damage_mult")
	return total

static func crit_multiplier(crit_chance: float, crit_damage: float, mods: RunModifiers = null) -> float:
	var chance: float = crit_chance
	if mods != null:
		chance += mods.add_total("crit_chance_add")
	chance = clampf(chance, 0.0, CRIT_CAP)
	return 1.0 + chance * (1.0 + crit_damage)

static func expected_hit(char_dps_value: float, cadence: float, base: float, g: float, s: float, crit_chance: float, crit_damage: float) -> float:
	return hit(char_dps_value, cadence, base, g, s) * crit_multiplier(crit_chance, crit_damage)
