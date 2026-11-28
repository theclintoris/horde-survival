extends RefCounted
class_name Rarity

const BASE_WEIGHTS := [60.0, 25.0, 10.0, 4.0, 1.0]
const LUCK_K := [0.0, 0.05, 0.10, 0.16, 0.24]
const MAGNITUDE := [1.0, 2.0, 3.0, 4.0, 5.0]
const DISCRETE := [1, 1, 2, 2, 3]
const LEVELS := [1, 2, 3, 4, 5]
## Ranks one aspect card adds, and the starting ranks a newly learned spell
## carries. Learning is free at common and uncommon because a new spell is
## already the reward; from rare on it also seeds a rank.
const ASPECT_RANKS := [1, 1, 2, 2, 3]
const LEARN_RANKS := [0, 0, 1, 1, 2]
const DAMAGE_CARD_BONUS := 1.25
const DISCRETE_STATS := ["Reroll", "Banish", "Lock", "Revive Charges", "Luck"]

static func weights(luck: int) -> Array[float]:
	var raw: Array[float] = []
	var total := 0.0
	for i in 5:
		var weight: float = BASE_WEIGHTS[i] * (1.0 + float(luck) * LUCK_K[i])
		raw.append(weight)
		total += weight
	for i in 5:
		raw[i] = raw[i] / total
	return raw

static func roll(rng: RandomNumberGenerator, luck: int) -> int:
	var unit := rng.randf()
	var cumulative := 0.0
	var table := weights(luck)
	for i in 5:
		cumulative += table[i]
		if unit < cumulative:
			return i
	return 4

static func magnitude(rarity: int) -> float:
	return MAGNITUDE[clampi(rarity, 0, 4)]

static func discrete(rarity: int) -> int:
	return DISCRETE[clampi(rarity, 0, 4)]

static func ability_levels(rarity: int) -> int:
	return LEVELS[clampi(rarity, 0, 4)]

static func aspect_ranks(rarity: int) -> int:
	return ASPECT_RANKS[clampi(rarity, 0, 4)]

static func learn_ranks(rarity: int) -> int:
	return LEARN_RANKS[clampi(rarity, 0, 4)]

static func value_for(card: Dictionary) -> float:
	var rolled: int = card.get("rarity", 0)
	if card.get("kind") == "ability":
		return float(ability_levels(rolled))
	if card.get("stat", "") in DISCRETE_STATS:
		return float(discrete(rolled))
	var base: float = card.get("base", 0.0)
	var value := base * magnitude(rolled)
	if card.get("damage_typed", false):
		value *= DAMAGE_CARD_BONUS
	return value
