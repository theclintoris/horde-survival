extends TestCase

# The wizard's shipped bases in `game/player/wizard.gd`: BASE_HEALTH = 100.0,
# SPEED = 5.0. Every profile under test is bound with those exact numbers.
const BASE_HP := 100.0
const BASE_SPEED := 5.0

func test_empty_stack_keeps_the_bases() -> void:
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, RunModifiers.new())
	assert_almost_eq(profile.max_hp(), 100.0, 0.0001, "base health")
	assert_almost_eq(profile.move_speed(), 5.0, 0.0001, "base speed")
	assert_almost_eq(profile.gold_multiplier(), 1.0, 0.0001, "base gold")
	assert_almost_eq(profile.damage_taken(0.2), 1.0, 0.0001, "base damage")

func test_bulwark_reduces_damage_below_half() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("damage_reduction_below_half", 0.15)
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, mods)
	assert_almost_eq(profile.damage_taken(0.49), 0.85, 0.0001, "below half takes 85%")
	assert_almost_eq(profile.damage_taken(0.51), 1.0, 0.0001, "above half takes 100%")

func test_bulwark_is_strictly_below_half() -> void:
	# Exactly half is not below half; an implementation using `<=` passes the
	# 0.49/0.51 cases but fails here.
	var mods := RunModifiers.new()
	mods.add_entry("damage_reduction_below_half", 0.15)
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, mods)
	assert_almost_eq(profile.damage_taken(0.5), 1.0, 0.0001, "exactly half takes 100%")

func test_hunger_gold_multiplier() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("gold_mult", 1.5)
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, mods)
	assert_almost_eq(profile.gold_multiplier(), 1.5, 0.0001, "hunger gold bonus")

func test_glass_cannon_reads_the_catalogue_hp_mult() -> void:
	var mods := RunModifiers.new()
	assert_true(mods.add("glass_cannon"), "glass cannon added")
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, mods)
	assert_almost_eq(mods.value_of("glass_cannon", "hp_mult", 1.0), 0.8, 0.0001, "row hp cost")
	assert_almost_eq(profile.max_hp(), 80.0, 0.0001, "max hp includes 0.8")

func test_extra_hp_entries_accumulate_multiplicatively() -> void:
	var mods := RunModifiers.new()
	mods.add_entry("hp_mult", 0.8)
	mods.add_entry("hp_mult", 0.8)
	var profile := RunProfile.new()
	profile.bind(BASE_HP, BASE_SPEED, mods)
	assert_almost_eq(profile.max_hp(), 64.0, 0.0001, "two extra multipliers multiply")
