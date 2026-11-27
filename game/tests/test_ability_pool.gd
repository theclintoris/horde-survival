extends TestCase

## The draft only ever offered upgrades of the starting spell, because
## `Main._draw_offers` never handed the class kit to `CardDeck.offers`: the deck
## fell back to the single starting id, so a wizard could never learn a second
## spell. These tests pin the pool and the consequence - a new ability appears.

func test_the_run_carries_the_whole_class_kit_as_its_pool() -> void:
	var main := Main.new()
	main.start_run("wizard")
	assert_eq(main.ability_pool.size(), 10, "the wizard holds ten abilities")
	assert_eq(str(main.ability_pool[0]), "arcane_bolt", "the opener leads the pool")
	main.free()

func test_a_level_up_can_offer_a_second_spell() -> void:
	var main := Main.new()
	main.start_run("wizard")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4601
	var learned := {}
	for i in 40:
		for card in CardDeck.offers(main.build.as_context(), rng, ["hit"], main.ability_pool):
			if str(card.get("kind", "")) == "ability" and str(card.get("replaces", "x")) == "":
				learned[str(card.get("ability_id", ""))] = true
	assert_true(learned.size() > 1, "a new ability reaches the draft, got %s" % [learned.keys()])
	main.free()
