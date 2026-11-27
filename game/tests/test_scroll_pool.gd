extends TestCase

const CATALOGUE := "res://run/run_modifiers.json"

const TIER_ONE := [
	"cinder_trail", "static_bloom", "last_rites", "creeping_rot", "deep_freeze", "tidecall",
	"reapers_step", "momentum", "bulwark", "second_wind", "glass_cannon", "hunger",
	"magnetised",
]
const TIER_TWO := [
	"echo", "overcharged", "overkill_carry", "time_dilation", "blood_tithe", "culling_mark",
]

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func test_no_element_without_an_imbue() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	for tier in [1, 2]:
		var offered := ScrollPool.offers(cat, [], "", _rng(11), tier, 6)
		assert_true(offered.size() > 0, "tier %d offers something" % tier)
		for id in offered:
			var row: Dictionary = cat[id]
			assert_eq(row["element"], "", "%s is element-free" % id)

func test_only_the_held_element_is_offered() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var rng := _rng(23)
	var seen := {}
	for i in 200:
		for id in ScrollPool.offers(cat, [], "Fire", rng, 1, 3):
			seen[id] = true
	assert_true(not seen.has("deep_freeze"), "no ice scroll for a fire build")
	assert_true(seen.has("cinder_trail"), "the held element is offered")

func test_taken_scrolls_never_reappear() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var taken: Array = TIER_ONE.duplicate()
	taken.erase("momentum")
	var last := ScrollPool.offers(cat, taken, "", _rng(5), 1, 3)
	assert_eq(last, ["momentum"], "only the untaken scroll is left")
	var all_taken: Array = TIER_ONE.duplicate()
	assert_eq(ScrollPool.offers(cat, all_taken, "", _rng(5), 1, 3), [], "nothing left to offer")

func test_offers_are_distinct() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var offered := ScrollPool.offers(cat, [], "", _rng(3), 1, 3)
	var unique := {}
	for id in offered:
		unique[id] = true
	assert_eq(offered.size(), 3, "three offers")
	assert_eq(unique.size(), 3, "three distinct offers")

func test_the_same_seed_offers_the_same_three() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var first := ScrollPool.offers(cat, [], "Fire", _rng(7), 1, 3)
	var second := ScrollPool.offers(cat, [], "Fire", _rng(7), 1, 3)
	assert_eq(first, second, "same seed same offers")
	assert_eq(first.size(), 3, "three offers")

func test_tiers_never_mix() -> void:
	var cat := RunModifiers.load_catalogue(CATALOGUE)
	var rng := _rng(31)
	for i in 50:
		for id in ScrollPool.offers(cat, [], "", rng, 1, 3):
			assert_true(TIER_ONE.has(id), id + " is tier one")
		for id in ScrollPool.offers(cat, [], "", rng, 2, 3):
			assert_true(TIER_TWO.has(id), id + " is tier two")
