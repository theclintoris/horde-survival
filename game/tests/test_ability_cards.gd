extends TestCase

const POOL := ["arcane_bolt", "zap", "heal", "guard", "nova"]

func _state(entries: Array) -> Dictionary:
	var abilities: Array = []
	for entry in entries:
		abilities.append({"ability_id": entry[0], "level": int(entry[1]), "imbue": "", "second_imbue": ""})
	return {"abilities": abilities, "ability_count": abilities.size(), "slots": 4, "luck": 0, "imbue": ""}

func _ability_cards(offers: Array) -> Array:
	var cards: Array = []
	for offer in offers:
		if str(offer.get("kind", "")) == "ability":
			cards.append(offer)
	return cards

func test_a_free_slot_can_offer_a_new_ability() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var state := _state([["arcane_bolt", 15], ["zap", 15]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], POOL))
		assert_eq(cards.size(), 1, "one ability card")
		assert_eq(str(cards[0]["replaces"]), "", "a new ability")
		assert_true(POOL.has(str(cards[0]["ability_id"])), "from the pool")
		assert_true(str(cards[0]["ability_id"]) != "arcane_bolt" and str(cards[0]["ability_id"]) != "zap", "not one already held")
		assert_eq(int(cards[0]["new_level"]), Rarity.ability_levels(int(cards[0]["rarity"])), "starts at its rolled level")

func test_a_full_build_only_offers_replacements() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var state := _state([["arcane_bolt", 3], ["zap", 3], ["heal", 3], ["guard", 3]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], POOL))
		assert_eq(cards.size(), 1, "one ability card")
		assert_true(str(cards[0]["replaces"]) != "", "names what it replaces")
		assert_true(["arcane_bolt", "zap", "heal", "guard"].has(str(cards[0]["replaces"])), "a held ability")

func test_an_upgrade_names_a_held_ability_and_raises_it() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var held := ["arcane_bolt", "zap", "heal", "guard"]
	var state := _state([["arcane_bolt", 15], ["zap", 3], ["heal", 15], ["guard", 15]])
	for i in 20:
		var cards := _ability_cards(CardDeck.offers(state, rng, ["hit"], held))
		assert_eq(cards.size(), 1, "one ability card")
		assert_eq(str(cards[0]["replaces"]), "zap", "the only upgradeable one")
		assert_eq(str(cards[0]["ability_id"]), "zap", "the card's own ability")
		assert_true(int(cards[0]["new_level"]) > 3, "a real upgrade")
		assert_true(int(cards[0]["new_level"]) <= 15, "never past the ceiling")

func test_a_pool_of_owned_abilities_offers_no_new_card() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var held := ["arcane_bolt", "zap", "heal", "guard"]
	var state := _state([["arcane_bolt", 10], ["zap", 10], ["heal", 10], ["guard", 10]])
	for i in 20:
		for card in _ability_cards(CardDeck.offers(state, rng, ["hit"], held)):
			assert_true(str(card["replaces"]) != "", "every card is a replacement")

func test_a_capped_full_build_is_offered_no_ability_card() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var state := _state([["arcane_bolt", 15], ["zap", 15], ["heal", 15], ["guard", 15]])
	for i in 20:
		var offers := CardDeck.offers(state, rng, ["hit"], POOL)
		assert_eq(_ability_cards(offers).size(), 0, "nothing left to offer")
		assert_eq(offers.size(), 3, "the screen still fills")

func test_the_deck_keeps_three_distinct_offers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var state := _state([["arcane_bolt", 3], ["zap", 3]])
	var offers := CardDeck.offers(state, rng, ["hit"], POOL)
	assert_eq(offers.size(), 3, "three offers")
	var ids: Array = []
	for offer in offers:
		assert_true(not ids.has(str(offer["id"])), "distinct ids")
		ids.append(str(offer["id"]))
