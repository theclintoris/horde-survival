extends RefCounted
class_name SpellText

## What a spell does, in one line.
##
## No class row carries prose, and a level-up card only prints the change it
## offers, so this is the one place that turns an `AbilityDef` plus the ranks a
## build holds into a sentence. The numbers are the same curves `Ability` casts
## with — `test_spell_text.gd` pins each one against a live ability so the two
## can never drift apart silently.

## One verb per emitter. A row whose emitter is missing keeps its own token
## rather than printing nothing, so a new emitter is visible the day it is
## added instead of silently blank.
const VERBS := {
	"projectile": "Fires a bolt at the nearest enemy",
	"nova": "Bursts around you",
	"line": "Pierces everything in a line",
	"pull_zone": "Pulls enemies toward a point",
	"mobility": "Blinks you toward your aim",
	"barrier": "Shields you",
	"revive": "Instantly revives a downed ally",
	"placed_rune": "Places a rune that burns what stands in it",
	"orbit": "Orbits around you",
	"slow_field": "Slows everything inside",
	"delayed_strike": "Calls down a delayed strike",
	"weapon": "Swings in an arc in front of you",
	"blessing": "Blesses the whole party",
	"aura": "Radiates while you stand in it",
}

## A row that heals says so instead of describing its shape: "Bursts around
## you" would bury the only thing that matters about Mend. A row that both
## heals and damages keeps its emitter verb, because the healing is a rider.
const HEAL_VERB := "Heals the party"
const AURA_HEAL_VERB := "Radiates healing while you stand in it"

## Emitters whose area is worth naming. A projectile's `area` is its splash,
## but a bolt's line already says "nearest enemy", so the metres are noise.
const AREA_EMITTERS := ["nova", "aura", "barrier", "placed_rune", "pull_zone",
		"slow_field", "delayed_strike", "revive"]

## Rank tags are abbreviated: the panel is 380 wide and a spell can hold four
## aspects, so full names would wrap the line into three rows.
const SHORT := {
	"strength": "Str",
	"speed": "Spd",
	"reach": "Rch",
	"multicast": "Mult",
	"shield": "Shld",
	"duration": "Dur",
	"reduction": "Red",
}

## What an imbued spell does. `CardText.IMBUE_DETAILS` stays the one-liner the
## pick card shows; these are the same rule read at panel depth, with the
## numbers from `res://ability/data/elements.json`.
const IMBUE_NOTES := {
	"Fire": "Fire — Burns for 4 damage over 3 s; the burn spreads.",
	"Water": "Water — Soaks enemies for 4 s and adds 8 healing over time.",
	"Lightning": "Lightning — Chains to 2 more enemies for 60% damage.",
	"Poison": "Poison — 2 damage over 8 s, stacking up to 5 times.",
	"Acid": "Acid — Corrodes armour by 5 for 6 s.",
	"Ice": "Ice — Chills for 3 s: 35% slower movement, 25% slower attacks.",
	"Light": "Light — 50% more damage to undead, plus a 12-point burst heal.",
	"Death": "Death — Executes enemies left below 10% health, draining 5%.",
}

## The whole line: verb, the numbers that apply, the ranks held, the imbue.
static func describe(definition: AbilityDef, ranks: Dictionary = {}, imbue := "") -> String:
	if definition == null:
		return ""
	var bits := _effect_bits(definition, ranks)
	bits.append_array(_tag_bits(ranks, imbue))
	return " · ".join(bits)

## What the spell does, without the ranks and imbue that the panel prints on
## their own line — keeps a wrapped sentence from ending on a bare separator.
static func effect_line(definition: AbilityDef, ranks: Dictionary = {}) -> String:
	if definition == null:
		return ""
	return " · ".join(_effect_bits(definition, ranks))

## "Str 3 · Spd 1 · Fire" — the modifiers, in the panel's accent colour.
static func tag_line(ranks: Dictionary = {}, imbue := "") -> String:
	return " · ".join(_tag_bits(ranks, imbue))

static func _effect_bits(definition: AbilityDef, ranks: Dictionary) -> PackedStringArray:
	var bits := PackedStringArray()
	bits.append(verb_for(definition))
	var damage := damage_of(definition, ranks)
	if damage > 0.0:
		bits.append("%s damage" % number(damage))
	var heal := heal_of(definition, ranks)
	if heal > 0.0:
		bits.append(("%s health" if heal_is_the_message(definition) else "heals %s")
				% number(heal))
	var shield := shield_of(definition, ranks)
	if shield > 0.0:
		bits.append("%s shield" % number(shield))
	var duration := duration_of(definition, ranks)
	if duration > 0.0:
		bits.append("%s s" % number(duration))
	var reduction := reduction_of(definition, ranks)
	if reduction > 0.0:
		bits.append("%s%% less damage" % number(reduction * 100.0))
	if not definition.cleanse.is_empty():
		bits.append("cleanses " + ", ".join(definition.cleanse))
	var cadence := cadence_of(definition, ranks)
	if cadence > 0.0:
		bits.append("%s s cooldown" % number(cadence))
	var area := area_of(definition, ranks)
	if area > 0.0:
		bits.append("%s m" % number(area))
	return bits

static func _tag_bits(ranks: Dictionary, imbue: String) -> PackedStringArray:
	var bits := PackedStringArray()
	var tags := rank_tags(ranks)
	if tags != "":
		bits.append(tags)
	if imbue != "":
		bits.append(imbue)
	return bits

static func verb_for(definition: AbilityDef) -> String:
	if definition == null:
		return ""
	if heal_is_the_message(definition):
		return AURA_HEAL_VERB if definition.emitter == "aura" else HEAL_VERB
	return str(VERBS.get(definition.emitter, definition.emitter))

## True when healing is the whole spell, not a rider on a damaging one.
static func heal_is_the_message(definition: AbilityDef) -> bool:
	if definition == null:
		return false
	return definition.base_1 <= 0.0 and definition.base_heal > 0.0

## Strength grows damage and heals alike, so both take the same curve.
static func damage_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	return definition.base_1 * _growth(Aspects.STRENGTH, ranks)

static func heal_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	return definition.base_heal * _growth(Aspects.STRENGTH, ranks)

static func shield_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	return definition.shield * _growth(Aspects.SHIELD, ranks)

static func duration_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	return definition.duration * _growth(Aspects.DURATION, ranks)

## Speed is multiplicative: every rank removes the same share of what is left.
static func cadence_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	var speed := pow(1.0 - Aspects.per_rank(Aspects.SPEED), _rank(ranks, Aspects.SPEED))
	return maxf(0.05, definition.cadence * speed)

static func area_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	if not (definition.emitter in AREA_EMITTERS):
		return 0.0
	return definition.area * _growth(Aspects.REACH, ranks)

## A ground effect's guard: two points a rank, never past half.
static func reduction_of(definition: AbilityDef, ranks: Dictionary = {}) -> float:
	if definition == null:
		return 0.0
	return minf(definition.reduction
			+ Aspects.per_rank(Aspects.REDUCTION) * float(_rank(ranks, Aspects.REDUCTION)), 0.50)

## "Str 3 · Spd 1", in the table's own order, skipping aspects never invested.
static func rank_tags(ranks: Dictionary) -> String:
	var bits := PackedStringArray()
	for aspect in SHORT.keys():
		var count := _rank(ranks, str(aspect))
		if count > 0:
			bits.append("%s %d" % [str(SHORT[aspect]), count])
	return " · ".join(bits)

## The imbue's own explanation, or an empty string for an unknown element.
static func imbue_note(element: String) -> String:
	return str(IMBUE_NOTES.get(element, ""))

## Whole numbers stay whole: "18 damage", not "18.0 damage".
static func number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d" % int(roundf(value))
	return "%.1f" % value

static func _growth(aspect: String, ranks: Dictionary) -> float:
	return 1.0 + Aspects.per_rank(aspect) * float(_rank(ranks, aspect))

static func _rank(ranks: Dictionary, aspect: String) -> int:
	return int(ranks.get(aspect, 0))
