extends TestCase

## Ranks worth checking: a fresh row, a mid-run build and a deep one, plus the
## aspects that are not Strength.
const MATRIX := [
	{"strength": 0, "speed": 0, "reach": 0},
	{"strength": 5, "speed": 3, "reach": 2},
	{"strength": 12, "speed": 9, "reach": 7, "shield": 4, "duration": 3, "reduction": 2},
]

## Rows between them covering every number the line can print.
const ROWS := ["arcane_bolt", "mace", "mend", "warding_light", "sanctuary",
		"consecration", "hymn_of_renewal", "absolution"]

func _ability(id: String, ranks: Dictionary) -> Ability:
	var ability: Ability = track(Ability.new())
	ability.definition = ClassKit.any_definition(id)
	ability.ranks = ranks
	return ability

func test_every_emitter_has_a_verb() -> void:
	for emitter in SpellText.VERBS.keys():
		var def := AbilityDef.new()
		def.emitter = str(emitter)
		def.base_1 = 1.0
		assert_true(SpellText.verb_for(def) != "", "%s has a verb" % emitter)

func test_the_line_prints_the_numbers_the_ability_casts() -> void:
	# The panel repeats `Ability`'s curves rather than sharing them, so this is
	# the block that keeps the two honest: change a curve in either place and
	# these assertions fail before a player reads a wrong number.
	for raw in MATRIX:
		var ranks: Dictionary = raw
		for id in ROWS:
			var ability := _ability(str(id), ranks)
			var def := ability.definition
			assert_almost_eq(SpellText.damage_of(def, ranks), ability.base(), 0.0001,
					"%s damage" % id)
			assert_almost_eq(SpellText.heal_of(def, ranks), ability.heal_base(), 0.0001,
					"%s heal" % id)
			assert_almost_eq(SpellText.cadence_of(def, ranks), ability.cast_cadence(), 0.0001,
					"%s cadence" % id)
			assert_almost_eq(SpellText.shield_of(def, ranks), ability.shield_value(), 0.0001,
					"%s shield" % id)
			assert_almost_eq(SpellText.duration_of(def, ranks), ability.effect_duration(), 0.0001,
					"%s duration" % id)
			assert_almost_eq(SpellText.reduction_of(def, ranks), ability.reduction_value(), 0.0001,
					"%s reduction" % id)
			if def.emitter in SpellText.AREA_EMITTERS:
				assert_almost_eq(SpellText.area_of(def, ranks), ability.cast_area(), 0.0001,
						"%s area" % id)

func test_a_heal_row_says_so_and_never_prints_zero_damage() -> void:
	var text := SpellText.describe(ClassKit.any_definition("mend"), {"strength": 2})
	assert_true(text.begins_with(SpellText.HEAL_VERB), "a heal leads with the heal")
	assert_true(not text.contains("0 damage"), "no zero damage: %s" % text)
	assert_true(text.contains("health"), "names the amount healed: %s" % text)

func test_a_rune_that_burns_and_heals_names_both() -> void:
	var text := SpellText.describe(ClassKit.any_definition("consecration"))
	assert_true(text.begins_with("Places a rune"), "keeps its emitter verb: %s" % text)
	assert_true(text.contains("damage"), "names the burn: %s" % text)
	assert_true(text.contains("heals"), "names the heal: %s" % text)

func test_an_aura_that_only_heals_reads_as_an_aura() -> void:
	var text := SpellText.describe(ClassKit.any_definition("hymn_of_renewal"))
	assert_true(text.begins_with(SpellText.AURA_HEAL_VERB), "aura heal verb: %s" % text)

func test_a_cleanse_is_named() -> void:
	var text := SpellText.describe(ClassKit.any_definition("absolution"))
	assert_true(text.contains("cleanses burn"), "names what it clears: %s" % text)

func test_ranks_append_as_short_tags() -> void:
	assert_eq(SpellText.rank_tags({}), "", "a fresh spell carries no tags")
	assert_eq(SpellText.rank_tags({"strength": 3, "speed": 1}), "Str 3 · Spd 1",
			"table order, short names")
	assert_eq(SpellText.rank_tags({"multicast": 2, "duration": 4, "shield": 1}),
			"Mult 2 · Shld 1 · Dur 4", "unknown-to-the-row aspects still print")

func test_the_imbue_appends_and_explains_itself() -> void:
	var text := SpellText.describe(ClassKit.any_definition("mace"), {}, "Fire")
	assert_true(text.ends_with("Fire"), "the element closes the line: %s" % text)
	var seen := {}
	for element in SpellText.IMBUE_NOTES.keys():
		var note := SpellText.imbue_note(str(element))
		assert_true(note.begins_with(str(element)), "%s names itself" % element)
		assert_true(not seen.has(note), "%s has its own note" % element)
		seen[note] = true
	assert_eq(SpellText.imbue_note("Mud"), "", "an unknown element explains nothing")

func test_an_unknown_emitter_explains_its_projectile_fallback() -> void:
	var def := AbilityDef.new()
	def.emitter = "beam"
	def.base_1 = 1.0
	assert_eq(SpellText.verb_for(def), SpellText.VERBS["projectile"], "describes the live cast")

func test_numbers_stay_whole_when_they_are() -> void:
	assert_eq(SpellText.number(18.0), "18", "whole")
	assert_eq(SpellText.number(1.5), "1.5", "half")
	assert_eq(SpellText.number(1.26), "1.3", "rounded to one place")

func test_a_missing_definition_prints_nothing() -> void:
	assert_eq(SpellText.describe(null), "", "no definition, no line")
